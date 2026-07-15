#!/usr/bin/perl -w
use strict;
use warnings;
use Getopt::Long;
use Data::Dumper;
use HTTP::Request ();
use JSON::PP qw(encode_json decode_json);
use LWP::UserAgent;
use HTTP::Headers;
use IO::Socket::SSL ;
use Encode qw(decode encode FB_HTMLCREF);
use POSIX qw( strftime );

# Constantes de statut
use constant  {
    OK   => 0,
    WARNING   => 1,
    CRITICAL  => 2,
    UNKNOWN  => 3,
    PROGNAME => $0
};

# Fonction pour quitter le programme avec un code sortie et un message
sub exitProgram {
    my ($code, $message) = @_;
    print $message."\n";
    exit $code;
}

my $options = {};
my $getOptError = GetOptions ($options,
    "help",
    "verbose",
    "scenario=s",
#    "instance=s",
    "api-url=s",
    "api-email=s",
    "api-password=s",
    "list-scenarii",
#    "list-instances"
);

if (!$getOptError) {
    exitProgram(UNKNOWN, "Unknown option(s) or invalid values are specified. Check option --help");
}

if (defined($options->{help})) {
    print_help();
}

sub print_help {
    my $message = "Available plugin options:\n".
        "--scenario (mandatory) ID of the scenario (use option --list-scenarii to show all scenarii).\n".
 #       "--instance   (mandatory) Name of the instance on which the scenario is executed.\n".
        "--api-url   (mandatory) Witbe API URL.\n".
        "--api-email   (mandatory) Witbe API username or email.\n".
        "--api-password   (mandatory) Witbe API password.\n".
        "--list-scenarii   (optionnal) list available scenarii.\n".
#        "--list-instances   (optionnal) list available instances for a specific scenario.\n".
        "--verbose   (optionnal) debug mode.\n".
        "--help (optionnal) prints this help text.\n";
    exitProgram(UNKNOWN, $message);
}

if (!defined($options->{'api-url'})
   || !defined($options->{'api-email'})
   || !defined($options->{'api-password'})) {
    exitProgram(UNKNOWN, "Missing API informations");
}

$options->{'api-url'} =~ s/\/$//;
my $ua = LWP::UserAgent->new(ssl_opts => { SSL_verify_mode => SSL_VERIFY_NONE });
#$ua->env_proxy;
$ua->proxy(['http', 'https'], 'http://srv-proxy.intranet.opt:3128');
printTasks() if (defined($options->{'list-scenarii'}));
#printInstances() if (defined($options->{'list-instances'}));

if (!defined($options->{scenario})
#   || !defined($options->{instance})
   || !defined($options->{'api-url'})
   || !defined($options->{'api-email'})
   || !defined($options->{'api-password'})) {
    exitProgram(UNKNOWN, "Missing mandatory options");
}

my $token = authenticate();
my $state = OK;
my @outputs = ();
my @metrics = ();
my $pluginOutput = "";

eval {
    my $instances = getMonitoringData($token, $options->{'scenario'});
    my $taskName = undef;
    foreach(@$instances) {
        if (!defined($_->{last_run_stats})) {
           push @outputs, "[Instance Id: ".$_->{id}." Aucune donnée]";
           $state = ($state ne CRITICAL ? WARNING : $state);
        } else {
			#modification retour de toute la request = rajout ->{metadata} devant les appels
            $_->{last_run_stats}->{metadata}->{city_name} = encode("utf8", $_->{last_run_stats}->{metadata}->{city_name}, FB_HTMLCREF);
            $taskName = encode("utf8", $_->{last_run_stats}->{metadata}->{task_name}, FB_HTMLCREF);
			#modification pour recuperer l'echec ou non du test
			my $result_ta = ($_->{last_run_stats}->{metadata}->{run_label}) ;
            my $robot = (defined($_->{last_run_stats}->{metadata}->{robot_name}) ? $_->{last_run_stats}->{metadata}->{robot_name} : 'unknown');
            my $model = (defined($_->{last_run_stats}->{metadata}->{model_name}) ? $_->{last_run_stats}->{metadata}->{model_name} : 'unknown');
            my $town = (defined($_->{last_run_stats}->{metadata}->{city_name}) ? $_->{last_run_stats}->{metadata}->{city_name} : 'unknown');
            my $lastCheck = (defined($_->{last_run_stats}->{metadata}->{measure_start_ts}) ? strftime("%d-%m-%Y %H:%M:%S", localtime($_->{last_run_stats}->{metadata}->{measure_start_ts} / 1000)) : 'unknown');
			my $metric1 = (($_->{last_run_stats}->{scenario}->{path}[0]->{path}[4]->{path}[3]->{path}[4]->{kpis}->{downloadBitrate})/1000);
			my $metric2 = (($_->{last_run_stats}->{scenario}->{path}[0]->{path}[4]->{path}[3]->{path}[7]->{kpis}->{uploadBitrate})/1000);
			my $metric3 = ($_->{last_run_stats}->{scenario}->{path}[0]->{path}[4]->{path}[3]->{path}[6]->{kpis}->{latenceChargee});
			my $metric4 = ($_->{last_run_stats}->{scenario}->{path}[0]->{path}[4]->{path}[3]->{path}[5]->{kpis}->{latenceNonChargee});
            push @outputs, "[Robot: ".$robot.", Modèle: ".$model.", Ville: ".$town.
                ", état: ".$result_ta.
                ", durée du test: ".($_->{last_run_stats}->{metadata}->{duration}/1000)."s".
				", vitesse de Download: ".$metric1."Mb/s".
				", vitesse d'Upload: ".$metric2."Mb/s".
				", latence chargée: ".$metric3."ms".
				", latence non chargée: ".$metric4."ms".
				", contrôle: ".$lastCheck."]";
			
            push @metrics, "'".$robot."/".$model."/".$town."/"."'downloadBitrate=".$metric1."Mb/s";
			push @metrics, "'".$robot."/".$model."/".$town."/"."'uploadBitrate=".$metric2."Mb/s";
			push @metrics, "'".$robot."/".$model."/".$town."/"."'latenceChargee=".$metric3."ms";
			push @metrics, "'".$robot."/".$model."/".$town."/"."'latenceNonChargee=".$metric4."ms";
            if ($result_ta ne 'Success') {
                $state = CRITICAL;
            }
        }

    }
    $pluginOutput = (scalar(@outputs) ? (defined($taskName) ? "Scenario: ".$taskName : '').". ".join(", ", @outputs)."|".join(" ", @metrics) : "No data");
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
            email => $options->{'api-email'},
            password => $options->{'api-password'}
        }
    };
    my $content = post($options->{'api-url'}."/sessions?force=1", $data);
    exitProgram(UNKNOWN, "Cannot get authentication_token after successfull auth request") if (!defined($content->{authentication_token}));
    return $content->{authentication_token};
}

sub deleteSession {
    my $token = shift;
    my $url = $options->{'api-url'}."/sessions?authentication_token=".$token;
    print "DELETE ".$url."\n"  if defined($options->{verbose});
    my $res = $ua->delete($url);
    exitProgram(UNKNOWN, "Could not delete session : ".$res->status_line) if (!$res->is_success);
}

sub getTasks {
    my $token = shift;
    my $taskName = (@_ ? shift : undef);
    my $content = get($options->{'api-url'}."/tasks?summary=1&authentication_token=".$token);
    exitProgram(UNKNOWN, "Cannot get tasks after successfull requests") if (!defined($content->{tasks}));
    my $tasks = $content->{tasks};
    exitProgram(UNKNOWN, "No task found") if (!scalar(@$tasks));
    return $content->{tasks} if (!defined($taskName));
    foreach(@$tasks) {
        return $_ if (defined($_->{id}) && defined($_->{name}) && $_{name} eq $taskName);
    }
    deleteSession($token);
    exitProgram(UNKNOWN, "Cannot find task (or its id) : \"".$taskName."\"");
}

sub printTasks {
    my $authToken = authenticate();
    eval {
        my $tasks = getTasks($authToken); 
        foreach(@$tasks) {
            print "Task name : \"".
                (defined($_->{name}) ? $_->{name} : 'unknown')."\",".
                " Task ID : ".(defined($_->{id}) ? $_->{id} : 'unknown')."\n";
        }
    };
    deleteSession($authToken);
    exit UNKNOWN;
}

sub getMonitoringData {
    my ($token, $taskId) = @_;
    my $instanceId = (@_ ? shift : undef);
    my $content = get($options->{'api-url'}."/tasks/".$taskId."/instances?authentication_token=".$token);
    exitProgram(UNKNOWN, "Cannot get tasks after successfull requests") if (!defined($content->{instances}));
    my $instances = $content->{instances};
    my $count = 0;
    exitProgram(UNKNOWN, "No instance found for taskId: ".$taskId) if (!scalar(@$instances));
    my @stats = ();
    foreach(@$instances) {
        exitProgram(UNKNOWN, 'Unknown instance ID for task ID : '.$taskId) if(!defined($_->{id}));
        $_->{last_run_stats} = (!defined($_->{'run_infos'}) || !defined($_->{'run_infos'}->{'last_run_uuid'}) ? undef : getRunStats($token, $_));
    }
    return $instances;
}


sub getRunStats {
    my ($token, $instance) = @_;
    my $lastRunTimestamp = time() - 86400;
    if ($instance->{'run_infos'}->{'last_run_date'} =~ /^([0-9]{4})\-([0-9]{2})\-([0-9]{2})T([0-9]{2})\:([0-9]{2})\:([0-9]{2})$/) {
      $lastRunTimestamp = POSIX::mktime($6, $5, $4, $3, ($2 - 1), ($1 - 1900));
    }
    my $content = get($options->{'api-url'}."/metrics/results/".$instance->{run_infos}->{last_run_uuid}.
        "?summary=1&authentication_token=".$token."&begin=".($lastRunTimestamp * 1000)."&end=".(time() * 1000)."&use_admin_session=1\n");
    if (!defined($content)
        || !defined($content->{metadata})
        || !defined($content->{metadata}->{duration})) {
            return undef
    }
 #   return $content->{metadata};
    return $content;
}

sub post {
    my ($url, $data) = @_;
    print "POST ".$url."\n" if defined($options->{verbose});
    my $header = ['Content-Type' => 'application/json; charset=UTF-8'];
    my $r = HTTP::Request->new('POST', $url, $header, encode_json($data));
    my $res = $ua->request($r);
    handleHTTPErrors($url, $res);
    return (defined($res->decoded_content) ? decode_json($res->decoded_content) : undef);
}

sub get {
    my $url = shift;
    print "GET ".$url."\n" if defined($options->{verbose});
    my $header = ['Content-Type' => 'application/json; charset=UTF-8'];
    my $r = HTTP::Request->new('GET', $url, $header);
    my $res = $ua->request($r);
    handleHTTPErrors($url, $res);
    return (defined($res->decoded_content) ? decode_json($res->decoded_content) : undef);
}

sub handleHTTPErrors {
    my ($url, $res) = @_;
    my $urlWithoutToken = $url;
    $urlWithoutToken =~ s/\?.*//;
    exitProgram(UNKNOWN, "Error requesting: ".$urlWithoutToken) if (!defined($res) || !defined($res->code));
    my $errorMessages = undef;
    eval {
        my $content = (defined($res->decoded_content) ? decode_json($res->decoded_content) : undef);
        my $errors = (defined($content) && defined($content->{errors}) ? $content->{errors} : undef);
        if (defined($errors) && scalar(@$errors)) {
            $errorMessages = join(", ", @$errors);
        }
    };
    if ($res->code >= 400 || $res->code == 204 || !$res->is_success) {
        exitProgram(UNKNOWN, "[Code HTTP: ".$res->code."] ".(defined($errorMessages) ? $errorMessages : $res->message));
    }
}
