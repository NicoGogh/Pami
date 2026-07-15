#!/usr/bin/perl
use strict;
use warnings;
use utf8;
use Encode qw(encode_utf8);
use LWP::UserAgent;
use LWP::ConnCache;
use JSON;
use Getopt::Long;

binmode(STDOUT, ":utf8");

my $verbose = 0;
my $jwt = $ENV{WITBE_DEVICE_EXECUTOR_JWT} // "";
my $history_limit = 100;
my $no_proxy = 0;

GetOptions(
    "verbose"        => \$verbose,
    "jwt=s"          => \$jwt,
    "history-limit=i"=> \$history_limit,
    "no-proxy"       => \$no_proxy,
);

$history_limit = 100 if !$history_limit || $history_limit < 1;

# Keep the same auth method and proxy defaults as legacy script.
my $proxy_url   = "http://srv-proxy.intranet.opt:3128";
my $api_base    = "https://opt-nc-ai.cloud.witbe.net/api/v1";
my $history_api = "https://opt-nc-ai.cloud.witbe.net/robot-proxy/device-executor/api/v1";
my $username    = 'api@witbe.net';
my $password    = 'CqV98VlJj8k';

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

my $use_proxy = $no_proxy ? 0 : 1;
my $ua = build_ua($use_proxy);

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

print "[2/4] Chargement devices + robots...\n" if $verbose;
my $devices_res = $ua->get("$api_base/devices?authentication_token=$token");
die "Erreur devices: " . $devices_res->status_line . "\n" unless $devices_res->is_success;

my $devices_data = decode_json_safe($devices_res->decoded_content);
die "Erreur devices: JSON invalide\n" unless $devices_data && ref($devices_data->{devices}) eq 'ARRAY';
my $devices = $devices_data->{devices};

my %robots;
foreach my $dev (@$devices) {
    my $rid = $dev->{robot_id} // $dev->{robot_uuid};
    next unless $rid;
    next if exists $robots{$rid};

    my $rres = $ua->get("$api_base/robots/$rid?authentication_token=$token");
    if ($rres->is_success) {
        my $rdata = decode_json_safe($rres->decoded_content) // {};
        $robots{$rid} = {
            id     => $rid,
            name   => $rdata->{name} // 'Inconnu',
            status => (ref($rdata->{status}) eq 'HASH' && ref($rdata->{status}->{connection}) eq 'HASH')
                ? ($rdata->{status}->{connection}->{name} // 'Inconnu')
                : 'Inconnu',
        };
    } else {
        $robots{$rid} = { id => $rid, name => 'Inconnu', status => 'Inconnu' };
    }
}

print "[3/4] Recuperation historique device-executor...\n" if $verbose;
if (!$jwt) {
    print "WARN: JWT absent. Fournir --jwt <token> ou WITBE_DEVICE_EXECUTOR_JWT pour lire l'historique des runs.\n";
}

my @rows;
my %scenario_count_by_device;
my $history_ua = build_ua($use_proxy);

foreach my $dev (@$devices) {
    my $device_id   = $dev->{id} // $dev->{uuid} // '';
    my $device_name = $dev->{name} // 'Inconnu';
    my $rid         = $dev->{robot_id} // $dev->{robot_uuid} // '';
    my $robot_name  = $rid && $robots{$rid} ? $robots{$rid}->{name} : 'Inconnu';
    my $robot_state = $rid && $robots{$rid} ? $robots{$rid}->{status} : 'Inconnu';

    if (!$jwt || !$device_id) {
        push @rows, {
            robot      => $robot_name,
            robot_stat => $robot_state,
            device     => $device_name,
            scenario   => 'N/A',
            run_status => 'N/A',
            started_at => 'N/A',
            finished_at=> 'N/A',
            run_id     => 'N/A',
            note       => $jwt ? 'Device ID manquant' : 'JWT manquant',
        };
        next;
    }

    my $hurl = "$history_api/devices/$device_id/history?limit=$history_limit";
    my $hreq = HTTP::Request->new(GET => $hurl);
    $hreq->header('Authorization' => "Bearer $jwt");
    my $hres = $history_ua->request($hreq);

    if (!$hres->is_success) {
        push @rows, {
            robot      => $robot_name,
            robot_stat => $robot_state,
            device     => $device_name,
            scenario   => 'N/A',
            run_status => 'N/A',
            started_at => 'N/A',
            finished_at=> 'N/A',
            run_id     => 'N/A',
            note       => "Erreur history: " . $hres->status_line,
        };
        next;
    }

    my $history = decode_json_safe($hres->decoded_content);
    if (!$history || ref($history) ne 'ARRAY') {
        push @rows, {
            robot      => $robot_name,
            robot_stat => $robot_state,
            device     => $device_name,
            scenario   => 'N/A',
            run_status => 'N/A',
            started_at => 'N/A',
            finished_at=> 'N/A',
            run_id     => 'N/A',
            note       => 'JSON history invalide',
        };
        next;
    }

    if (!@$history) {
        push @rows, {
            robot      => $robot_name,
            robot_stat => $robot_state,
            device     => $device_name,
            scenario   => 'N/A',
            run_status => 'N/A',
            started_at => 'N/A',
            finished_at=> 'N/A',
            run_id     => 'N/A',
            note       => 'Aucun run',
        };
        next;
    }

    foreach my $run (@$history) {
        my $scenario = $run->{test_case_name} // $run->{test_case_id} // 'Inconnu';
        $scenario_count_by_device{$device_name}{$scenario}++;
        push @rows, {
            robot      => $robot_name,
            robot_stat => $robot_state,
            device     => $device_name,
            scenario   => $scenario,
            run_status => $run->{status} // 'N/A',
            started_at => $run->{started_at} // 'N/A',
            finished_at=> $run->{finished_at} // 'N/A',
            run_id     => $run->{id} // 'N/A',
            note       => $run->{queue_type} // 'N/A',
        };
    }
}

print "[4/4] Affichage inventaire runs...\n" if $verbose;

print "=" x 220 . "\n";
printf "%-24s | %-10s | %-22s | %-70s | %-12s | %-27s | %-27s | %-36s\n",
    "ROBOT", "R_STAT", "DEVICE", "SCENARIO", "RUN_STAT", "STARTED_AT", "FINISHED_AT", "RUN_ID / NOTE";
print "=" x 220 . "\n";

foreach my $row (@rows) {
    my $run_or_note = ($row->{run_id} // '') ne 'N/A' ? $row->{run_id} : ($row->{note} // 'N/A');
    printf "%-24s | %-10s | %-22s | %-70s | %-12s | %-27s | %-27s | %-36s\n",
        smart_truncate($row->{robot}, 24),
        smart_truncate($row->{robot_stat}, 10),
        smart_truncate($row->{device}, 22),
        smart_truncate($row->{scenario}, 70),
        smart_truncate($row->{run_status}, 12),
        smart_truncate($row->{started_at}, 27),
        smart_truncate($row->{finished_at}, 27),
        smart_truncate($run_or_note, 36);
}

print "-" x 220 . "\n";
my $device_count = scalar(@$devices);
my $robot_count  = scalar(keys %robots);
my $run_count    = scalar(grep { ($_->{run_id} // 'N/A') ne 'N/A' } @rows);
print "Robots: $robot_count | Devices: $device_count | Runs remontes: $run_count\n";

if (%scenario_count_by_device) {
    print "\nSynthese scenarios par device:\n";
    foreach my $device (sort keys %scenario_count_by_device) {
        foreach my $scenario (sort keys %{$scenario_count_by_device{$device}}) {
            my $c = $scenario_count_by_device{$device}{$scenario};
            print " - $device => $scenario : $c run(s)\n";
        }
    }
}

$ua->delete("$api_base/sessions?authentication_token=$token");

exit 0;
