#!/usr/bin/perl
use strict;
use warnings;
use utf8;
use Encode qw(encode_utf8);
use LWP::UserAgent;
use LWP::ConnCache;
use HTTP::Request;
use JSON;
use Getopt::Long;
use POSIX qw(strftime);
use threads;
use threads::shared;
use File::Spec;

binmode(STDOUT, ":utf8");

my $verbose = 0;
my $jwt = "";
my $jwt_file = "";
my $jwt_source = "none";
my $history_limit = 100;
my $no_proxy = 0;

GetOptions(
    "verbose"        => \$verbose,
    "jwt-file=s"     => \$jwt_file,
    "history-limit=i"=> \$history_limit,
    "no-proxy"       => \$no_proxy,
);

$history_limit = 100 if !$history_limit || $history_limit < 1;

# Keep the same auth method and proxy defaults as legacy script.
my $proxy_url   = "http://srv-proxy.intranet.opt:3128";
my $api_base    = "https://opt-nc-ai.cloud.witbe.net/api/v1";
my $history_api = "https://opt-nc-ai.cloud.witbe.net/robot-proxy/device-executor/api/v1";
my $catalogs_api = "https://opt-nc-ai.cloud.witbe.net/maestro/witbe-asset-manager/api/v1/catalogs";
my $schedules_api_base = "https://opt-nc-ai.cloud.witbe.net/maestro/robot-manager-api/api/v1/devices";
my $username    = 'api@witbe.net';
my $password    = 'CqV98VlJj8k';

sub read_text_file {
    my ($path) = @_;
    return undef unless defined $path && $path ne "" && -e $path;
    open my $fh, '<', $path or return undef;
    local $/;
    my $content = <$fh>;
    close $fh;
    return $content;
}

sub extract_token_from_content {
    my ($content) = @_;
    return undef unless defined $content && $content ne "";
    if ($content =~ /"(?:authentication_token|token|jwt)"\s*:\s*"([^"]+)"/s) {
        return $1;
    }
    $content =~ s/^\s+|\s+$//g;
    $content =~ s/^['"]|['"]$//g;
    return $content if $content =~ /^[A-Za-z0-9._\-]+$/;
    return undef;
}

sub normalize_bearer_token {
    my ($value) = @_;
    return "" unless defined $value;
    $value =~ s/^\s+|\s+$//g;
    $value =~ s/^Bearer\s+//i;
    return $value;
}

sub extract_jwt_from_cookie_string {
    my ($cookie_str) = @_;
    return "" unless defined $cookie_str && $cookie_str ne "";
    if ($cookie_str =~ /(?:^|;\s*)jwt=([^;]+)/i) {
        my $jwt = $1;
        $jwt =~ s/%2E/./ig;
        $jwt =~ s/%2D/-/ig;
        $jwt =~ s/%5F/_/ig;
        return normalize_bearer_token($jwt);
    }
    return "";
}

sub extract_device_tokens {
    my ($device_detail) = @_;
    return () unless ref($device_detail) eq 'HASH';

    my @candidates;
    my @keys = qw(
        authentication_token
        token
        jwt
        access_token
        device_token
        device_jwt
        resources_pool_token
    );

    foreach my $k (@keys) {
        my $v = $device_detail->{$k};
        next unless defined $v && $v ne '';
        push @candidates, normalize_bearer_token($v);
    }

    # Some payloads keep credentials in nested hashes.
    if (ref($device_detail->{credentials}) eq 'HASH') {
        foreach my $k (@keys) {
            my $v = $device_detail->{credentials}{$k};
            next unless defined $v && $v ne '';
            push @candidates, normalize_bearer_token($v);
        }
    }

    my %seen;
    return grep { defined $_ && $_ ne '' && !$seen{$_}++ } @candidates;
}

sub extract_run_status {
    my ($run) = @_;
    return 'N/A' unless ref($run) eq 'HASH';

    my @scalar_keys = qw(status execution_status run_status state result);
    foreach my $k (@scalar_keys) {
        my $v = $run->{$k};
        next unless defined $v;
        if (ref($v) eq 'HASH') {
            foreach my $nested_k (qw(name status state label value result)) {
                my $nested_v = $v->{$nested_k};
                return $nested_v if defined $nested_v && $nested_v ne '';
            }
            next;
        }
        return $v if $v ne '';
    }

    return 'N/A';
}

sub select_effective_run {
    my ($runs_ref) = @_;
    return undef unless ref($runs_ref) eq 'ARRAY' && @$runs_ref;

    my $candidate = $runs_ref->[0];
    my $status = lc(extract_run_status($candidate));
    if ($status eq 'running' && @$runs_ref > 1) {
        return $runs_ref->[1];
    }

    return $candidate;
}

sub fetch_run_label_details {
    my ($http_ua, $api_base_url, $auth_token, $robot_id, $started_at, $run_id) = @_;

    my $result = {
        run_label_status => 'N/A',
        run_reason       => 'N/A',
    };

    return $result unless defined $robot_id && $robot_id ne '' && $robot_id ne 'N/A';
    return $result unless defined $run_id && $run_id ne '' && $run_id ne 'N/A';
    return $result unless defined $started_at && $started_at ne '' && $started_at ne 'N/A';
    return $result unless $started_at =~ /^(\d{4})-(\d{2})-(\d{2})/;

    my ($yyyy, $mm, $dd) = ($1, $2, $3);
    my $url = "$api_base_url/robots/$robot_id/80/static/data/results/done/$yyyy/$mm/$dd/"
        . "witbe-results-handler/destinations/dataserver/$run_id.json"
        . "?authentication_token=$auth_token";

    my $res = $http_ua->get($url);
    return $result unless $res->is_success;

    my $data = decode_json_safe($res->decoded_content);
    return $result unless ref($data) eq 'HASH';

    if (ref($data->{metadata}) eq 'HASH') {
        my $run_label = $data->{metadata}{run_label};
        if (defined $run_label && $run_label ne '') {
            $result->{run_label_status} = $run_label;
        } else {
            my $run_status = $data->{metadata}{run_status};
            $result->{run_label_status} = $run_status if defined $run_status && $run_status ne '';
        }

        my $run_reason = $data->{metadata}{run_reason};
        $result->{run_reason} = $run_reason if defined $run_reason && $run_reason ne '';
    }

    if (ref($data->{data}) eq 'HASH') {
        my $run_label = $data->{data}{run_label};
        if (defined $run_label && $run_label ne '' && $result->{run_label_status} eq 'N/A') {
            $result->{run_label_status} = $run_label;
        }

        my $run_reason = $data->{data}{run_reason};
        if (defined $run_reason && $run_reason ne '' && $result->{run_reason} eq 'N/A') {
            $result->{run_reason} = $run_reason;
        }
    }

    my $direct_run_label = $data->{run_label};
    if (defined $direct_run_label && $direct_run_label ne '' && $result->{run_label_status} eq 'N/A') {
        $result->{run_label_status} = $direct_run_label;
    }

    my $direct_run_reason = $data->{run_reason};
    if (defined $direct_run_reason && $direct_run_reason ne '' && $result->{run_reason} eq 'N/A') {
        $result->{run_reason} = $direct_run_reason;
    }

    return $result;
}

sub collect_known_device_ids {
    my ($node, $known_ref, $found_ref) = @_;
    return unless defined $node;

    if (ref($node) eq 'HASH') {
        foreach my $k (qw(id device_id uuid)) {
            my $v = $node->{$k};
            if (defined $v && exists $known_ref->{$v}) {
                $found_ref->{$v} = 1;
            }
        }
        foreach my $v (values %$node) {
            collect_known_device_ids($v, $known_ref, $found_ref);
        }
        return;
    }

    if (ref($node) eq 'ARRAY') {
        foreach my $item (@$node) {
            collect_known_device_ids($item, $known_ref, $found_ref);
        }
    }
}

sub resolve_jwt_token {
    my $home_dir = $ENV{HOME} // $ENV{USERPROFILE} // '';
    if ($home_dir eq '' && defined $ENV{HOMEDRIVE} && defined $ENV{HOMEPATH}) {
        $home_dir = $ENV{HOMEDRIVE} . $ENV{HOMEPATH};
    }

    my @env_keys = qw(
        WITBE_JWT_TOKEN
        WITBE_DEVICE_EXECUTOR_JWT
        WITBE_DEVICE_EXECUTOR_TOKEN
        WITBE_RESOURCES_POOL_TOKEN
        WITBE_RESOURCE_POOL_TOKEN
        WITBE_RESOURCES_POOL_JWT
    );
    foreach my $key (@env_keys) {
        my $value = $ENV{$key};
        if (defined $value && $value ne "") {
            $jwt_source = "env:$key";
            return normalize_bearer_token($value);
        }
    }

    my @cookie_env_keys = qw(WITBE_COOKIE HTTP_COOKIE);
    foreach my $key (@cookie_env_keys) {
        my $cookie_value = $ENV{$key};
        next unless defined $cookie_value && $cookie_value ne "";
        my $jwt_from_cookie = extract_jwt_from_cookie_string($cookie_value);
        if ($jwt_from_cookie ne "") {
            $jwt_source = "env-cookie:$key";
            return $jwt_from_cookie;
        }
    }

    if ($jwt_file ne "") {
        my $content = read_text_file($jwt_file);
        my $token = extract_token_from_content($content);
        if (defined $token && $token ne "") {
            $jwt_source = "file:$jwt_file";
            return normalize_bearer_token($token);
        }
    }

    my @candidate_files = grep { defined $_ && $_ ne "" } (
        $ENV{WITBE_JWT_TOKEN_FILE},
        File::Spec->catfile(($ENV{APPDATA} // ''), 'Witbe', 'auth.json'),
        File::Spec->catfile(($ENV{APPDATA} // ''), 'Witbe', 'jwt.txt'),
        File::Spec->catfile(($ENV{LOCALAPPDATA} // ''), 'Witbe', 'auth.json'),
        File::Spec->catfile($home_dir, '.config', 'witbe', 'auth.json'),
        File::Spec->catfile($home_dir, '.config', 'witbe', 'jwt.txt'),
        File::Spec->catfile($home_dir, '.witbe', 'auth.json'),
        File::Spec->catfile($home_dir, '.witbe', 'jwt.txt'),
    );

    foreach my $path (@candidate_files) {
        my $content = read_text_file($path);
        my $token = extract_token_from_content($content);
        if (defined $token && $token ne "") {
            $jwt_source = "file:$path";
            return normalize_bearer_token($token);
        }
    }

    $jwt_source = "none";
    return "";
}

sub build_history_headers {
    my ($machine_id, $jwt_token) = @_;
    my $normalized_token = normalize_bearer_token($jwt_token);
    my %headers = (
        'Content-Type' => 'application/json',
    );
    $headers{'MachineID'} = $machine_id if defined $machine_id && $machine_id ne "";
    $headers{'Authorization'} = "Bearer $normalized_token" if defined $normalized_token && $normalized_token ne "";
    return \%headers;
}

sub device_executor_get_json {
    my ($http_ua, $machine_id, $path, $jwt_token) = @_;
    my $url = "https://opt-nc-ai.cloud.witbe.net/robot-proxy/device-executor" . $path;
    my $req = HTTP::Request->new(GET => $url);
    my $headers = build_history_headers($machine_id, $jwt_token);
    foreach my $header_name (keys %$headers) {
        $req->header($header_name => $headers->{$header_name});
    }
    my $res = $http_ua->request($req);
    return ($res, decode_json_safe($res->decoded_content));
}

sub device_executor_get_json_with_auth_token {
    my ($http_ua, $machine_id, $path, $auth_token) = @_;
    my $sep = ($path =~ /\?/) ? '&' : '?';
    my $url = "https://opt-nc-ai.cloud.witbe.net/robot-proxy/device-executor" . $path . $sep . "authentication_token=$auth_token";
    my $req = HTTP::Request->new(GET => $url);
    $req->header('Content-Type' => 'application/json');
    $req->header('MachineID' => $machine_id) if defined $machine_id && $machine_id ne "";
    my $res = $http_ua->request($req);
    return ($res, decode_json_safe($res->decoded_content));
}

sub build_ua {
    my ($use_proxy) = @_;
    my $ua = LWP::UserAgent->new;
    $ua->ssl_opts(verify_hostname => 0, SSL_verify_mode => 0x00);
    $ua->timeout(45);
    $ua->conn_cache(LWP::ConnCache->new());
    if ($use_proxy) {
        $ua->proxy(['http', 'https'], $proxy_url);
    }
    return $ua;
}

sub decode_json_safe {
    my ($content) = @_;
    my $data = eval { decode_json($content) };
    return $data if defined $data;
    return undef;
}

sub smart_truncate {
    my ($str, $max_len) = @_;
    return "" unless defined $str;
    $str =~ s/[[:cntrl:]]/ /g;
    if (length($str) > $max_len) {
        return substr($str, 0, $max_len - 3) . "...";
    }
    return $str;
}

sub format_run_timestamp_for_table {
    my ($ts) = @_;
    return 'N/A' unless defined $ts;
    return 'N/A' if ref($ts);
    return 'N/A' if $ts eq '';

    # Keep only up to seconds (remove fraction and timezone suffix).
    $ts =~ s/\.\d+//;
    $ts =~ s/(?:Z|[+-]\d{2}:?\d{2})$//;
    return $ts;
}

sub scalar_or_na {
    my ($value) = @_;
    return 'N/A' unless defined $value;
    return 'N/A' if ref($value);
    return 'N/A' if $value eq '';
    return $value;
}

sub extract_status_name {
    my ($status_hash, $key) = @_;
    return 'N/A' unless ref($status_hash) eq 'HASH';
    my $node = $status_hash->{$key};
    return 'N/A' unless ref($node) eq 'HASH';
    return scalar_or_na($node->{name});
}

sub extract_robot_type {
    my ($robot) = @_;
    return 'N/A' unless ref($robot) eq 'HASH';

    my $robot_type = $robot->{robot_type};
    if (defined $robot_type) {
        if (ref($robot_type) eq 'HASH') {
            my $name = scalar_or_na($robot_type->{name});
            return $name if $name ne 'N/A';
        } elsif (!ref($robot_type)) {
            return $robot_type if $robot_type ne '';
        }
    }

    my $os_type = scalar_or_na($robot->{os_type});
    return $os_type if $os_type ne 'N/A';
    return 'N/A';
}

sub extract_device_type {
    my ($device) = @_;
    return 'N/A' unless ref($device) eq 'HASH';

    my $model = $device->{model};
    if (ref($model) eq 'HASH') {
        my $model_name = scalar_or_na($model->{name});
        return $model_name if $model_name ne 'N/A';
    }

    my $fallback = scalar_or_na($device->{model_id});
    return $fallback if $fallback ne 'N/A';

    return 'N/A';
}

sub extract_device_status {
    my ($device) = @_;
    return 'N/A' unless ref($device) eq 'HASH';

    my $status = $device->{status};
    if (ref($status) eq 'HASH') {
        my $status_name = scalar_or_na($status->{name});
        return $status_name if $status_name ne 'N/A';

        if (ref($status->{operational_status}) eq 'HASH') {
            my $op_status_name = scalar_or_na($status->{operational_status}{name});
            return $op_status_name if $op_status_name ne 'N/A';
        }
    } elsif (!ref($status)) {
        return $status if defined $status && $status ne '';
    }

    return 'N/A';
}

sub extract_device_operational_status {
    my ($device) = @_;
    return 'N/A' unless ref($device) eq 'HASH';

    my $status = $device->{status};
    return 'N/A' unless ref($status) eq 'HASH';

    if (ref($status->{operational_status}) eq 'HASH') {
        my $op_status_name = scalar_or_na($status->{operational_status}{name});
        return $op_status_name if $op_status_name ne 'N/A';
    }

    my $flat_name = scalar_or_na($status->{operational_status_name});
    return $flat_name if $flat_name ne 'N/A';

    return 'N/A';
}

sub extract_named_property {
    my ($device, $wanted_name) = @_;
    return 'N/A' unless ref($device) eq 'HASH';
    return 'N/A' unless defined $wanted_name && $wanted_name ne '';

    my $wanted_lc = lc($wanted_name);

    my @array_containers = qw(properties_attributes internal_properties_attributes properties internal_properties);
    foreach my $container_name (@array_containers) {
        my $container = $device->{$container_name};
        next unless defined $container;

        if (ref($container) eq 'ARRAY') {
            foreach my $entry (@$container) {
                next unless ref($entry) eq 'HASH';
                my $name = $entry->{name} // $entry->{key} // $entry->{property_name} // '';
                next unless $name ne '' && lc($name) eq $wanted_lc;
                my $value = scalar_or_na($entry->{value});
                $value = scalar_or_na($entry->{content}) if $value eq 'N/A';
                $value = scalar_or_na($entry->{property_value}) if $value eq 'N/A';
                return $value if $value ne 'N/A';
            }
            next;
        }

        if (ref($container) eq 'HASH') {
            foreach my $k (keys %$container) {
                next unless lc($k) eq $wanted_lc;
                my $value = scalar_or_na($container->{$k});
                return $value if $value ne 'N/A';
            }
        }
    }

    return 'N/A';
}

my $use_proxy = $no_proxy ? 0 : 1;
my $ua = build_ua($use_proxy);

my $session_active :shared = 1;
my $heartbeat_thread;

print "[1/4] Authentification /api/v1/sessions...\n" if $verbose;
my $auth_res = $ua->post(
    "$api_base/sessions",
    'Content-Type' => 'application/json',
    Content        => encode_json({ username => $username, password => $password }),
);
die "Erreur auth: " . $auth_res->status_line . "\n" unless $auth_res->is_success;

my $auth_data = decode_json_safe($auth_res->decoded_content);
die "Erreur auth: reponse JSON invalide\n" unless $auth_data && $auth_data->{authentication_token};
my $token = $auth_data->{authentication_token};

$heartbeat_thread = threads->create(sub {
    my $thread_ua = build_ua($use_proxy);
    while ($session_active) {
        my $heartbeat_req = HTTP::Request->new(POST => "$api_base/heartbeats?authentication_token=$token");
        $thread_ua->request($heartbeat_req);
        for (my $i = 0; $i < 30; $i++) {
            last if !$session_active;
            sleep(1);
        }
    }
});

print "[2/4] Chargement devices + robots...\n" if $verbose;
my $devices_res = $ua->get("$api_base/devices?authentication_token=$token");
die "Erreur devices: " . $devices_res->status_line . "\n" unless $devices_res->is_success;

my $devices_data = decode_json_safe($devices_res->decoded_content);
die "Erreur devices: JSON invalide\n" unless $devices_data && ref($devices_data->{devices}) eq 'ARRAY';
my $devices = $devices_data->{devices};

my %robots;
my $robots_res = $ua->get("$api_base/robots?authentication_token=$token");
if ($robots_res->is_success) {
    my $robots_data = decode_json_safe($robots_res->decoded_content);
    if ($robots_data && ref($robots_data->{robots}) eq 'ARRAY') {
        foreach my $rdata (@{$robots_data->{robots}}) {
            next unless ref($rdata) eq 'HASH';
            my $rid = $rdata->{id} // $rdata->{uuid} // '';
            next unless $rid ne '';

            my $status = (ref($rdata->{status}) eq 'HASH') ? $rdata->{status} : {};
            my $license_expiration = scalar_or_na($rdata->{license_expiration});
            if ($license_expiration eq 'N/A') {
                $license_expiration = scalar_or_na($rdata->{licence_expiration});
            }

            $robots{$rid} = {
                id                 => $rid,
                name               => scalar_or_na($rdata->{name}),
                robot_status       => extract_status_name($status, 'connection'),
                operational_status => extract_status_name($status, 'operational_status'),
                license_status     => extract_status_name($status, 'license'),
                license_expiration => $license_expiration,
                type               => extract_robot_type($rdata),
            };
        }
    }
}

foreach my $dev (@$devices) {
    my $rid = $dev->{robot_id} // $dev->{robot_uuid} // '';
    next unless $rid ne '';
    next if exists $robots{$rid};

    $robots{$rid} = {
        id                 => $rid,
        name               => 'Inconnu',
        robot_status       => 'N/A',
        operational_status => 'N/A',
        license_status     => 'N/A',
        license_expiration => 'N/A',
        type               => 'N/A',
    };
}

print "[3/4] Chargement catalogues Testset + schedules...\n" if $verbose;
my %testset_name_by_id;
my %testset_case_by_id;
my %testset_script_by_id;
my @scripts_catalog;
my @scenarios_catalog;
my $catalogs_url = "$catalogs_api?authentication_token=$token&q%5Bcatalog_type_eq%5D=Testset";
my $catalogs_res = $ua->get($catalogs_url);
if ($catalogs_res->is_success) {
    my $catalogs_data = decode_json_safe($catalogs_res->decoded_content);
    if ($catalogs_data && ref($catalogs_data->{catalogs}) eq 'ARRAY') {
        foreach my $catalog (@{$catalogs_data->{catalogs}}) {
            my $testset_id = $catalog->{id};
            next unless defined $testset_id && $testset_id ne '';

            my $scenario_name = $catalog->{name} // '';
            my $scenario_case = '';
            my $scenario_script = '';
            if ($scenario_name eq '' && ref($catalog->{catalogs_vod_assets_attributes}) eq 'ARRAY' && @{$catalog->{catalogs_vod_assets_attributes}}) {
                $scenario_name = $catalog->{catalogs_vod_assets_attributes}[0]{name} // '';
            }
            if (ref($catalog->{catalogs_vod_assets_attributes}) eq 'ARRAY' && @{$catalog->{catalogs_vod_assets_attributes}}) {
                $scenario_case = $catalog->{catalogs_vod_assets_attributes}[0]{name} // '';
            }

            # Resolve authoritative script path from catalog detail endpoint.
            my $catalog_detail_url = "$catalogs_api/$testset_id?authentication_token=$token";
            my $catalog_detail_res = $ua->get($catalog_detail_url);
            if ($catalog_detail_res->is_success) {
                my $catalog_detail = decode_json_safe($catalog_detail_res->decoded_content);
                if ($catalog_detail && ref($catalog_detail->{catalogs_vod_assets_attributes}) eq 'ARRAY' && @{$catalog_detail->{catalogs_vod_assets_attributes}}) {
                    my $asset = $catalog_detail->{catalogs_vod_assets_attributes}[0];
                    $scenario_script = $asset->{name} // '';
                    if ($scenario_script eq '' && ref($asset->{vod_asset}) eq 'HASH') {
                        $scenario_script = $asset->{vod_asset}->{name} // '';
                    }
                }
            }

            $scenario_name = $testset_id if $scenario_name eq '';
            $testset_name_by_id{$testset_id} = $scenario_name;
            $testset_case_by_id{$testset_id} = $scenario_case;
            $testset_script_by_id{$testset_id} = $scenario_script;
            push @scenarios_catalog, {
                id     => scalar_or_na($testset_id),
                name   => scalar_or_na($scenario_name),
                script => scalar_or_na($scenario_script),
            };
        }
    }
}

my $vod_assets_url = "https://opt-nc-ai.cloud.witbe.net/maestro/witbe-asset-manager/api/v1/vod_assets"
    . "?authentication_token=$token&summary=1&flat=1&q%5Basset_type_eq%5D=Testcase";
my $vod_assets_res = $ua->get($vod_assets_url);
if ($vod_assets_res->is_success) {
    my $vod_assets_data = decode_json_safe($vod_assets_res->decoded_content);
    if ($vod_assets_data && ref($vod_assets_data->{vod_assets}) eq 'ARRAY') {
        @scripts_catalog = map {
            {
                id   => scalar_or_na($_->{id}),
                name => scalar_or_na($_->{name}),
            }
        } grep { ref($_) eq 'HASH' } @{$vod_assets_data->{vod_assets}};
    }
}

print "[3/4] Recuperation scheduler + historique device-executor...\n" if $verbose;
my @rows;
my $history_ua = build_ua($use_proxy);
my %device_extra_by_id;
my %run_label_details_by_key;

if ($jwt eq "") {
    $jwt = resolve_jwt_token();
    print "INFO: source token history = $jwt_source\n" if $verbose;
}

if ($jwt eq "") {
    # Fallback: try legacy auth token as bearer if no JWT was auto-discovered.
    $jwt = $token;
    $jwt_source = "fallback:authentication_token";
    print "INFO: JWT introuvable via env/fichier, tentative avec authentication_token en Bearer.\n" if $verbose;
}

if (!$jwt) {
    print "INFO: JWT absent. Les schedules seront recuperes via robot-manager-api, mais l'historique device-executor sera ignore.\n";
}

my %known_device_ids = map {
    my $id = $_->{id} // $_->{uuid} // '';
    $id ne '' ? ($id => 1) : ()
} @$devices;

my %machine_id_by_device_id;
if ($jwt ne '') {
    foreach my $machine_id (keys %robots) {
        my ($devexec_res, $devexec_data) = device_executor_get_json(
            $history_ua,
            $machine_id,
            "/api/v1/devices",
            $jwt
        );

        next unless $devexec_res->is_success;

        my %found_ids;
        collect_known_device_ids($devexec_data, \%known_device_ids, \%found_ids);

        foreach my $device_id (keys %found_ids) {
            $machine_id_by_device_id{$device_id} = $machine_id
                if !exists $machine_id_by_device_id{$device_id};
        }

        print "INFO: machine mapping $machine_id => " . scalar(keys %found_ids) . " device(s) connus\n" if $verbose;
    }
}

foreach my $dev (@$devices) {
    my $device_id   = $dev->{id} // $dev->{uuid} // '';
    my $device_name = $dev->{name} // 'Inconnu';
    my $rid         = $dev->{robot_id} // $dev->{robot_uuid} // '';
    my $robot_name  = $rid && exists $robots{$rid} ? $robots{$rid}{name} : 'Inconnu';
    my $robot_state = $rid && exists $robots{$rid} ? $robots{$rid}{robot_status} : 'Inconnu';
    my $robot_operational_state = $rid && exists $robots{$rid} ? $robots{$rid}{operational_status} : 'Inconnu';
    my $device_status = extract_device_status($dev);
    my $skip_last_run_check = (
        lc($robot_state // '') ne 'available'
        || lc($robot_operational_state // '') ne 'active'
        || lc($device_status // '') ne 'active'
    );

    if ($device_id eq '') {
        push @rows, {
            robot      => $robot_name,
            robot_id   => ($rid ne '' ? $rid : 'N/A'),
            robot_stat => $robot_state,
            device     => $device_name,
            scenario   => 'N/A',
            run_label_status => 'N/A',
            failure_reason => 'N/A',
            run_status => 'N/A',
            started_at => 'N/A',
            finished_at=> 'N/A',
            run_id     => 'N/A',
            note       => 'Device ID manquant',
        };
        next;
    }

    my $sched_url = "$schedules_api_base/$device_id/schedules?authentication_token=$token";
    my $sched_res = $ua->get($sched_url);

    print "INFO: history URL device=$device_id => /robot-proxy/device-executor/api/v1/devices/$device_id/history\n" if $verbose;

    my @device_token_candidates;
    my %device_extra = (
        mobileNumber     => extract_named_property($dev, 'mobileNumber'),
        phone_site       => extract_named_property($dev, 'phone_site'),
        mob_switch_center=> extract_named_property($dev, 'mob_switch_center'),
    );
    if ($device_extra{phone_site} eq 'N/A') {
        $device_extra{phone_site} = extract_named_property($dev, 'phone_sit');
    }
    my $device_detail_res = $ua->get("$api_base/devices/$device_id?authentication_token=$token");
    if ($device_detail_res->is_success) {
        my $device_detail = decode_json_safe($device_detail_res->decoded_content);
        @device_token_candidates = extract_device_tokens($device_detail);

        foreach my $k (qw(mobileNumber phone_site mob_switch_center)) {
            if ((!defined $device_extra{$k} || $device_extra{$k} eq 'N/A') && ref($device_detail) eq 'HASH') {
                $device_extra{$k} = extract_named_property($device_detail, $k);
            }
        }
        if ((!defined $device_extra{phone_site} || $device_extra{phone_site} eq 'N/A') && ref($device_detail) eq 'HASH') {
            $device_extra{phone_site} = extract_named_property($device_detail, 'phone_sit');
        }

        print "INFO: device token(s) detecte(s) pour $device_id: " . scalar(@device_token_candidates) . "\n" if $verbose;
    }

    if ($device_id ne '') {
        $device_extra_by_id{$device_id} = { %device_extra };
    }

    if ($skip_last_run_check && $verbose) {
        print "INFO: last run ignore pour device=$device_id robot_status=$robot_state robot_operational_status=$robot_operational_state device_status=$device_status\n";
    }

    my $history_rows = [];
    if (!$skip_last_run_check && $jwt ne '') {
        my @machine_id_candidates = grep { defined $_ && $_ ne '' } (
            $machine_id_by_device_id{$device_id},
            $rid,
            $device_id,
            ''
        );
        my %seen_machine_id;
        my $history_ok = 0;

        foreach my $machine_id (@machine_id_candidates) {
            next if $seen_machine_id{$machine_id}++;

            my ($hist_res, $hist_data) = device_executor_get_json(
                $history_ua,
                $machine_id,
                "/api/v1/devices/$device_id/history",
                $jwt
            );

            if ($hist_res->is_success && ref($hist_data) eq 'ARRAY') {
                $history_rows = $hist_data;
                $history_ok = 1;
                print "INFO: history OK pour device=$device_id (MachineID=" . ($machine_id eq '' ? '<none>' : $machine_id) . ") rows=" . scalar(@$history_rows) . "\n" if $verbose;
                last;
            }

            # Legacy fallback aligned with old script behavior: authentication_token query param.
            my ($hist_res_legacy, $hist_data_legacy) = device_executor_get_json_with_auth_token(
                $history_ua,
                $machine_id,
                "/api/v1/devices/$device_id/history",
                $token
            );

            if ($hist_res_legacy->is_success && ref($hist_data_legacy) eq 'ARRAY') {
                $history_rows = $hist_data_legacy;
                $history_ok = 1;
                print "INFO: history OK (auth_token query) pour device=$device_id (MachineID=" . ($machine_id eq '' ? '<none>' : $machine_id) . ") rows=" . scalar(@$history_rows) . "\n" if $verbose;
                last;
            }

            # Device-level token fallback when exposed by /api/v1/devices/{id}.
            if (@device_token_candidates) {
                foreach my $dev_token (@device_token_candidates) {
                    my ($hist_res_dev, $hist_data_dev) = device_executor_get_json(
                        $history_ua,
                        $machine_id,
                        "/api/v1/devices/$device_id/history",
                        $dev_token
                    );
                    if ($hist_res_dev->is_success && ref($hist_data_dev) eq 'ARRAY') {
                        $history_rows = $hist_data_dev;
                        $history_ok = 1;
                        print "INFO: history OK (device token) pour device=$device_id (MachineID=" . ($machine_id eq '' ? '<none>' : $machine_id) . ") rows=" . scalar(@$history_rows) . "\n" if $verbose;
                        last;
                    }
                }
                last if $history_ok;
            }

            if ($verbose) {
                my $body = $hist_res->decoded_content // '';
                $body =~ s/[\r\n]+/ /g;
                $body = smart_truncate($body, 160);
                my $legacy_body = $hist_res_legacy->decoded_content // '';
                $legacy_body =~ s/[\r\n]+/ /g;
                $legacy_body = smart_truncate($legacy_body, 160);
                print "WARN: history KO device=$device_id (MachineID=" . ($machine_id eq '' ? '<none>' : $machine_id) . ") bearer=" . $hist_res->status_line . " body=$body | auth_token=" . $hist_res_legacy->status_line . " body=$legacy_body\n";
            }
        }

        if (!$history_ok && $verbose) {
            print "WARN: historique indisponible pour device=$device_id, colonnes STATUS/LAST_RUN_ID/STARTED_AT/FINISHED_AT a N/A.\n";
            print "INFO: fournir un vrai JWT device-executor via WITBE_JWT_TOKEN, WITBE_DEVICE_EXECUTOR_JWT ou --jwt-file <fichier>.\n";
        }
    }

    my %runs_by_test_case_id;
    my %runs_by_test_case_name;
    my %test_case_id_by_name;
    foreach my $run (@$history_rows) {
        my $case_id = $run->{test_case_id} // '';
        my $case_name = $run->{test_case_name} // '';

        if ($case_id ne '') {
            push @{$runs_by_test_case_id{$case_id}}, $run;
        }
        if ($case_name ne '') {
            push @{$runs_by_test_case_name{$case_name}}, $run;
        }
        if ($case_name ne '' && $case_id ne '' && !exists $test_case_id_by_name{$case_name}) {
            $test_case_id_by_name{$case_name} = $case_id;
        }
    }

    if ($sched_res->is_success) {
        my $sched_data = decode_json_safe($sched_res->decoded_content);
        my $schedules = ($sched_data && ref($sched_data->{schedules}) eq 'ARRAY') ? $sched_data->{schedules} : [];

        if (@$schedules) {
            foreach my $sch (@$schedules) {
                my $test_set_id = $sch->{test_set_id} // '';
                my $scenario = ($test_set_id ne '' && exists $testset_name_by_id{$test_set_id})
                    ? $testset_name_by_id{$test_set_id}
                    : ($test_set_id ne '' ? $test_set_id : 'N/A');
                my $scenario_script = ($test_set_id ne '' && exists $testset_script_by_id{$test_set_id} && $testset_script_by_id{$test_set_id} ne '')
                    ? $testset_script_by_id{$test_set_id}
                    : 'N/A';

                my $expected_case = '';
                if ($scenario_script ne 'N/A') {
                    $expected_case = $scenario_script;
                } elsif ($test_set_id ne '' && exists $testset_case_by_id{$test_set_id}) {
                    $expected_case = $testset_case_by_id{$test_set_id};
                }

                my $run_label_status = 'N/A';
                my $failure_reason = 'N/A';
                my $last_run;
                if (!$skip_last_run_check) {
                    my $expected_test_case_id = ($expected_case ne '' && exists $test_case_id_by_name{$expected_case})
                        ? $test_case_id_by_name{$expected_case}
                        : '';

                    if ($expected_test_case_id ne '' && exists $runs_by_test_case_id{$expected_test_case_id}) {
                        $last_run = select_effective_run($runs_by_test_case_id{$expected_test_case_id});
                    } elsif ($expected_case ne '' && exists $runs_by_test_case_name{$expected_case}) {
                        $last_run = select_effective_run($runs_by_test_case_name{$expected_case});
                    } elsif (@$history_rows) {
                        my @matched_runs;
                        foreach my $run (@$history_rows) {
                            if (($run->{test_case_name} // '') =~ /\Q$scenario\E/i) {
                                push @matched_runs, $run;
                            }
                        }
                        $last_run = select_effective_run(\@matched_runs) if @matched_runs;
                    }

                    if ($last_run) {
                        my $resolved_last_run_id = $last_run->{id} // 'N/A';
                        my $resolved_started_at = $last_run->{started_at} // 'N/A';
                        my $cache_key = join('|', ($rid // ''), ($resolved_last_run_id // ''), ($resolved_started_at // ''));
                        my $label_details;
                        if (exists $run_label_details_by_key{$cache_key}) {
                            $label_details = $run_label_details_by_key{$cache_key};
                        } else {
                            $label_details = fetch_run_label_details(
                                $ua,
                                $api_base,
                                $token,
                                $rid,
                                $resolved_started_at,
                                $resolved_last_run_id,
                            );
                            $run_label_details_by_key{$cache_key} = $label_details;
                        }

                        if (ref($label_details) eq 'HASH') {
                            $run_label_status = $label_details->{run_label_status} // 'N/A';
                            if (lc($run_label_status) eq 'failure') {
                                $failure_reason = $label_details->{run_reason} // 'N/A';
                            }
                        }
                    }
                }

                push @rows, {
                    robot           => $robot_name,
                    robot_id        => ($rid ne '' ? $rid : 'N/A'),
                    robot_stat      => $robot_state,
                    device          => $device_name,
                    scenario        => $scenario,
                    script          => $scenario_script,
                    status          => $last_run ? extract_run_status($last_run) : 'N/A',
                    run_label_status=> $run_label_status,
                    failure_reason  => $failure_reason,
                    started_at      => $last_run ? ($last_run->{started_at} // 'N/A') : 'N/A',
                    finished_at     => $last_run ? ($last_run->{finished_at} // 'N/A') : 'N/A',
                    last_run_id     => $last_run ? ($last_run->{id} // 'N/A') : 'N/A',
                };
            }
        } else {
            push @rows, {
                robot           => $robot_name,
                robot_id        => ($rid ne '' ? $rid : 'N/A'),
                robot_stat      => $robot_state,
                device          => $device_name,
                scenario        => 'N/A',
                script          => 'N/A',
                status          => 'N/A',
                run_label_status=> 'N/A',
                failure_reason  => 'N/A',
                started_at      => 'N/A',
                finished_at     => 'N/A',
                last_run_id     => 'N/A',
            };
        }
    } else {
        push @rows, {
            robot           => $robot_name,
            robot_id        => ($rid ne '' ? $rid : 'N/A'),
            robot_stat      => $robot_state,
            device          => $device_name,
            scenario        => 'N/A',
            script          => 'N/A',
            status          => 'N/A',
            run_label_status=> 'N/A',
            failure_reason  => 'N/A',
            started_at      => 'N/A',
            finished_at     => 'N/A',
            last_run_id     => 'N/A',
        };
    }
}

print "\n[Tableau Robots]\n";
print "=" x 166 . "\n";
printf "%-24s | %-36s | %-16s | %-20s | %-16s | %-24s | %-12s\n",
    "ROBOT_NAME", "ROBOT_ID", "ROBOT_STATUS", "OPERATIONAL_STATUS", "LICENSE_STATUS", "LICENSE_EXPIRATION", "TYPE";
print "=" x 166 . "\n";
foreach my $robot_id (sort { ($robots{$a}{name} // '') cmp ($robots{$b}{name} // '') } keys %robots) {
    my $robot = $robots{$robot_id};
    printf "%-24s | %-36s | %-16s | %-20s | %-16s | %-24s | %-12s\n",
        smart_truncate($robot->{name} // 'N/A', 24),
        smart_truncate($robot_id, 36),
        smart_truncate($robot->{robot_status} // 'N/A', 16),
        smart_truncate($robot->{operational_status} // 'N/A', 20),
        smart_truncate($robot->{license_status} // 'N/A', 16),
        smart_truncate($robot->{license_expiration} // 'N/A', 24),
        smart_truncate($robot->{type} // 'N/A', 12);
}
print "-" x 166 . "\n";

print "\n[Tableau Devices]\n";
print "=" x 205 . "\n";
printf "%-12s | %-36s | %-24s | %-36s | %-13s | %-14s | %-15s | %-12s | %-19s\n",
    "DEVICE_NAME", "DEVICE_ID", "ROBOT_NAME", "ROBOT_ID", "DEVICE_TYPE", "DEVICE_STATUS", "MOBILE_NUMBER", "PHONE_SITE", "MOB_SWITCH_CENTER";
print "=" x 205 . "\n";
foreach my $dev (sort { ($a->{name} // '') cmp ($b->{name} // '') } @$devices) {
    my $device_id = $dev->{id} // $dev->{uuid} // 'N/A';
    my $device_name = $dev->{name} // 'N/A';
    my $rid = $dev->{robot_id} // $dev->{robot_uuid} // 'N/A';
    my $robot_name = ($rid ne 'N/A' && exists $robots{$rid}) ? ($robots{$rid}{name} // 'N/A') : 'N/A';
    my $device_type = extract_device_type($dev);
    my $device_status = extract_device_status($dev);
    my $device_operational_status = extract_device_operational_status($dev);
    my $extra = ($device_id ne 'N/A' && exists $device_extra_by_id{$device_id}) ? $device_extra_by_id{$device_id} : {};
    my $mobile_number = extract_named_property($dev, 'mobileNumber');
    my $phone_site = extract_named_property($dev, 'phone_site');
    if ($phone_site eq 'N/A') {
        $phone_site = extract_named_property($dev, 'phone_sit');
    }
    my $mob_switch_center = extract_named_property($dev, 'mob_switch_center');

    if ($mobile_number eq 'N/A' && ref($extra) eq 'HASH') {
        $mobile_number = $extra->{mobileNumber} // 'N/A';
    }
    if ($phone_site eq 'N/A' && ref($extra) eq 'HASH') {
        $phone_site = $extra->{phone_site} // 'N/A';
    }
    if ($mob_switch_center eq 'N/A' && ref($extra) eq 'HASH') {
        $mob_switch_center = $extra->{mob_switch_center} // 'N/A';
    }

    printf "%-12s | %-36s | %-24s | %-36s | %-13s | %-14s | %-15s | %-12s | %-19s\n",
        smart_truncate($device_name, 12),
        smart_truncate($device_id, 36),
        smart_truncate($robot_name, 24),
        smart_truncate($rid, 36),
        smart_truncate($device_type, 13),
        smart_truncate($device_status, 14),
        smart_truncate($mobile_number, 15),
        smart_truncate($phone_site, 12),
        smart_truncate($mob_switch_center, 19);
}
print "-" x 205 . "\n\n";

print "[Tableau Scripts Scenarios]\n";
print "=" x 215 . "\n";
printf "%-35s | %-36s | %-88s | %-36s | %-8s\n",
    "SCENARIO_NAME", "SCENARIO_ID", "SCRIPT_NAME", "SCRIPT_ID", "LINKED";
print "=" x 215 . "\n";

my %script_id_by_name;
foreach my $script (@scripts_catalog) {
    next unless ref($script) eq 'HASH';
    my $script_name = $script->{name} // '';
    my $script_id = $script->{id} // 'N/A';
    next if $script_name eq '' || exists $script_id_by_name{$script_name};
    $script_id_by_name{$script_name} = $script_id;
}

my %linked_script_names;

foreach my $scenario (sort { ($a->{name} // '') cmp ($b->{name} // '') } @scenarios_catalog) {
    my $scenario_name = $scenario->{name} // 'N/A';
    my $scenario_id = $scenario->{id} // 'N/A';
    my $script_name = $scenario->{script} // 'N/A';
    my $script_id = exists $script_id_by_name{$script_name} ? $script_id_by_name{$script_name} : 'N/A';
    my $linked = ($script_name ne 'N/A' && $script_name ne '') ? 'Yes' : 'No';
    $linked_script_names{$script_name} = 1 if $script_name ne 'N/A' && $script_name ne '';

    printf "%-35s | %-36s | %-88s | %-36s | %-8s\n",
        smart_truncate($scenario_name, 35),
        smart_truncate($scenario_id, 36),
        smart_truncate($script_name, 88),
        smart_truncate($script_id, 36),
        smart_truncate($linked, 8);
}

foreach my $script (sort { ($a->{name} // '') cmp ($b->{name} // '') } @scripts_catalog) {
    next unless ref($script) eq 'HASH';
    my $script_name = $script->{name} // 'N/A';
    my $script_id = $script->{id} // 'N/A';
    next if $script_name eq 'N/A' || $script_name eq '';
    next if exists $linked_script_names{$script_name};

    printf "%-35s | %-36s | %-88s | %-36s | %-8s\n",
        smart_truncate('N/A', 35),
        smart_truncate('N/A', 36),
        smart_truncate($script_name, 88),
        smart_truncate($script_id, 36),
        smart_truncate('No', 8);
}
print "-" x 215 . "\n\n";

print "[Tableau Last Runs]\n";

print "=" x 269 . "\n";
printf "%-13s | %-24s | %-36s | %-19s | %-19s | %-11s | %-16s | %-110s\n",
    "DEVICE", "SCENARIO", "LAST_RUN_ID", "STARTED_AT", "FINISHED_AT", "TASK_STATUS", "SCENARIO_STATUS", "FAILURE_REASON";
print "=" x 269 . "\n";

foreach my $row (@rows) {
    printf "%-13s | %-24s | %-36s | %-19s | %-19s | %-11s | %-16s | %-110s\n",
        smart_truncate($row->{device}, 13),
        smart_truncate($row->{scenario}, 24),
        smart_truncate($row->{last_run_id}, 36),
        smart_truncate(format_run_timestamp_for_table($row->{started_at}), 19),
        smart_truncate(format_run_timestamp_for_table($row->{finished_at}), 19),
        smart_truncate($row->{status}, 11),
        smart_truncate($row->{run_label_status}, 16),
        smart_truncate($row->{failure_reason}, 110);
}

print "-" x 269 . "\n";
my $device_count = scalar(@$devices);
my $robot_count  = scalar(keys %robots);
my $row_count    = scalar(@rows);
print "Robots: $robot_count | Devices: $device_count | Rows: $row_count\n";

$session_active = 0;
$heartbeat_thread->join if $heartbeat_thread;
$ua->delete("$api_base/sessions?authentication_token=$token");

exit 0;
