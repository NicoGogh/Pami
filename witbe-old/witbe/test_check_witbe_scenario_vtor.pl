#!/usr/bin/perl -w
use strict;
use warnings;
use Getopt::Long;
use Data::Dumper;
use HTTP::Request ();
use JSON::PP qw(encode_json decode_json);
use LWP::UserAgent;
use HTTP::Headers;
use IO::Socket::SSL;
use Encode qw(decode encode FB_HTMLCREF);
use POSIX qw(strftime);

use constant {
    OK       => 0,
    WARNING  => 1,
    CRITICAL => 2,
    UNKNOWN  => 3,
    PROGNAME => $0
};

sub exitProgram {
    my ($code, $message) = @_;
    print $message . "\n";
    exit $code;
}

my $options = {};
my $getOptError = GetOptions(
    $options,
    "help",
    "verbose",
    "scenario=s",
    "api-url=s",
    "api-email=s",
    "api-password=s",
    "list-scenarii",
);

if (!$getOptError) {
    exitProgram(UNKNOWN, "Unknown option(s) or invalid values are specified. Check option --help");
}
print_help() if defined($options->{help});

sub print_help {
    my $message = "Available plugin options:\n" .
        "--scenario (mandatory) ID of the scenario (use option --list-scenarii to show all scenarii).\n" .
        "--api-url (mandatory) Witbe API URL.\n" .
        "--api-email (mandatory) Witbe API username or email.\n" .
        "--api-password (mandatory) Witbe API password.\n" .
        "--list-scenarii (optional) list available scenarii.\n" .
        "--verbose (optional) debug mode.\n" .
        "--help (optional) prints this help text.\n";
    exitProgram(UNKNOWN, $message);
}

$options->{'api-url'} =~ s/\/$//; # Remove trailing slash if present
my $ua = LWP::UserAgent->new(ssl_opts => { SSL_verify_mode => SSL_VERIFY_NONE });
$ua->proxy(['http', 'https'], 'http://srv-proxy.intranet.opt:3128'); # Adjust proxy settings as necessary

printTasks() if defined($options->{'list-scenarii'});

if (!defined($options->{scenario})) {
    exitProgram(UNKNOWN, "Missing mandatory options");
}

my $token = authenticate();

my $state = OK;
my @outputs = ();
my @metrics = ();
my $pluginOutput = "";

eval {
    my $instances = getMonitoringData($token, $options->{'scenario'});
    my $taskName;

    foreach (@$instances) {
        if (!defined($_->{last_run_stats})) {
            push @outputs, "[Instance Id: " . $_->{id} . " No data available]";
            $state = ($state != CRITICAL ? WARNING : $state);
        } else {
            $_->{last_run_stats}->{metadata}->{city_name} = encode("utf8", $_->{last_run_stats}->{metadata}->{city_name}, FB_HTMLCREF);
            $taskName = encode("utf8", $_->{last_run_stats}->{metadata}->{task_name}, FB_HTMLCREF);

            my $result_ta = $_->{last_run_stats}->{metadata}->{run_label};
            my $robot = $_->{last_run_stats}->{metadata}->{robot_name} // 'unknown';
            my $model = $_->{last_run_stats}->{metadata}->{model_name} // 'unknown';
            my $town = $_->{last_run_stats}->{metadata}->{city_name} // 'unknown';
            my $lastCheck = defined($_->{last_run_stats}->{metadata}->{measure_start_ts}) ? strftime("%Y-%m-%d %H:%M:%S", localtime($_->{last_run_stats}->{metadata}->{measure_start_ts} / 1000)) : 'unknown';
            my $metric1 = ($_->{last_run_stats}->{metadata}->{duration}) / 1000;

            push @outputs, "[Robot: $robot, Model: $model, City: $town, Status: $result_ta, Test Duration: ${metric1}s, Last Check: $lastCheck]";
            # Ensure perfdata is formatted without spaces around "=" and no spaces between value and unit
            push @metrics, "'$robot/$model/$town'=${metric1}s";
        }
    }
    $pluginOutput = @outputs ? (defined($taskName) ? "Scenario: $taskName" : '') . ". " . join(", ", @outputs) . "|" . join(" ", @metrics) : "No data";
    $state = UNKNOWN if ($pluginOutput eq "No data");
};
if ($@) {
    $pluginOutput = $@;
    $state = UNKNOWN;
}
exitProgram($state, $pluginOutput);

sub authenticate {
    my $data = {
        admin_user => {
            email    => $options->{'api-email'},
            password => $options->{'api-password'}
        }
    };
    my $content = post($options->{'api-url'} . "/sessions?force=1", $data);
    exitProgram(UNKNOWN, "Cannot get authentication_token after successful auth request") if (!defined($content->{authentication_token}));
    return $content->{authentication_token};
}

sub getMonitoringData {
    my ($token, $taskId) = @_;
    my $content = get($options->{'api-url'} . "/tasks/" . $taskId . "/instances?authentication_token=" . $token);
    exitProgram(UNKNOWN, "Cannot get tasks after successful requests") if (!defined($content->{instances}));
    my $instances = $content->{instances};
    exitProgram(UNKNOWN, "No instance found for taskId: $taskId") if (!scalar(@$instances));
    foreach (@$instances) {
        $_->{last_run_stats} = defined($_->{'run_infos'}->{'last_run_uuid'}) ? getRunStats($token, $_) : undef;
    }
    return $instances;
}

sub getRunStats {
    my ($token, $instance) = @_;
    my $lastRunTimestamp = time() - 86400; # 24 heures en arrière
    if ($instance->{'run_infos'}->{'last_run_date'} =~ /^([0-9]{4})-([0-9]{2})-([0-9]{2})T([0-9]{2}):([0-9]{2}):([0-9]{2})$/) {
        $lastRunTimestamp = POSIX::mktime($6, $5, $4, $3, ($2 - 1), ($1 - 1900));
    }

    my $begin_ts = $lastRunTimestamp * 1000;
    my $end_ts = time() * 1000;
    my $content = get($options->{'api-url'} . "/metrics/results/" . $instance->{'run_infos'}->{'last_run_uuid'} . "?summary=1&authentication_token=" . $token . "&begin=$begin_ts&end=$end_ts&use_admin_session=1");
    
    return undef unless (defined($content) && defined($content->{metadata}) && defined($content->{metadata}->{duration}));
    return $content;
}

sub post {
    my ($url, $data) = @_;
    my $header = ['Content-Type' => 'application/json; charset=UTF-8'];
    my $r = HTTP::Request->new('POST', $url, $header, encode_json($data));
    my $res = $ua->request($r);
    handleHTTPErrors($url, $res);
    return decode_json($res->decoded_content) if defined($res->decoded_content);
    return undef;
}

sub get {
    my $url = shift;
    print "GET " . $url . "\n" if defined($options->{verbose});
    my $header = ['Content-Type' => 'application/json; charset=UTF-8'];
    my $r = HTTP::Request->new('GET', $url, $header);
    my $res = $ua->request($r);
    handleHTTPErrors($url, $res);
    return decode_json($res->decoded_content) if defined($res->decoded_content);
    return undef;
}

sub printTasks {
    my $token = authenticate();
    my $content = get($options->{'api-url'} . "/tasks?summary=1&authentication_token=" . $token);
    exitProgram(UNKNOWN, "Cannot get tasks list") if (!defined($content) || !defined($content->{'tasks'}));

    foreach my $task (@{$content->{'tasks'}}) {
        my $name = encode("utf8", $task->{'name'}, FB_HTMLCREF);
        my $uuid = $task->{'uuid'};
        print "Nom : $name, UUID : $uuid\n";
    }

    exit OK;
}


sub handleHTTPErrors {
    my ($url, $res) = @_;
    my $urlWithoutToken = $url;
    $urlWithoutToken =~ s/\?.*//;
    exitProgram(UNKNOWN, "Error requesting: " . $urlWithoutToken) if (!defined($res) || !defined($res->code));
    my $errorMessages;
    eval {
        my $content = decode_json($res->decoded_content) if defined($res->decoded_content);
        my $errors = $content->{errors} if defined($content) and defined($content->{errors});
        if (defined($errors) and scalar(@$errors)) {
            $errorMessages = join(", ", @$errors);
        }
    };
    if ($res->code >= 400 || $res->code == 204 || !$res->is_success) {
        exitProgram(UNKNOWN, "[Code HTTP: " . $res->code . "] " . (defined($errorMessages) ? $errorMessages : $res->message));
    }
}
