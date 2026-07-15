#!/usr/bin/perl -w
use strict;
use warnings;
use Getopt::Long;
use LWP::UserAgent;
use IO::Socket::SSL;
use Data::Dumper;
use Cwd 'abs_path';
use Time::Local 'timelocal';
use Time::HiRes qw(gettimeofday);

use constant  {
    OK   => 0,
    WARNING   => 1,
    CRITICAL  => 2,
    UNKNOWN  => 3,
    PROGNAME => $0
};

my $programFolder = abs_path($0);
$programFolder =~ s/\/bin\/[\w0-9\-\.]+$//i;

sub exitProgram {
    my ($code, $message) = @_;
    print $message."\n";
    exit $code;
}

my $options = {};
my $getOptError = GetOptions ($options,
    "help",
    "verbose",
    "centengine=s",
    "service=s",
    "url=s"
);

if (defined($options->{help})) {
    print_help();
}
if (!$getOptError) {
    writeLog(UNKNOWN, "Unknown option(s) or invalid values are specified. Check option --help");
}
sub print_help {
    my $message = "Available plugin options:\n".
        "--centengine  (mandatory) Path to centreon engine rw pipe (default: /var/lib/centreon-engine/rw/centengine.cmd).\n".
        "--url  (mandatory) URL source to download CSV data file (default: http://10.150.1.100/centreon/index.php?mode=csv).\n".
        "--service  (mandatory) centreon target service name (same for each FM host) which will receive the alarmes (default: Alarmes).\n".
        "--verbose (optionnal) DEBUG mode. .\n";
    print $message;
    exit UNKNOWN;
}
if (!defined($options->{url}) || !defined($options->{centengine}) || !defined($options->{service})) {
    exitProgram(UNKNOWN, "Missing mandatory options --url, --centengine, --service");
}
if (!-w $options->{centengine}) {
    exitProgram(UNKNOWN, "Centreon Engine external command pipe (".$options->{centengine}.")is not writable");
}

my $ua = LWP::UserAgent->new(
    timeout => 10,
    ssl_opts => { SSL_verify_mode => SSL_VERIFY_NONE }
);
#$ua->env_proxy;
#$ua->proxy(['http', 'https'], 'http://srv-proxy.intranet.opt:3128');
my $response = $ua->get($options->{url});
 
if (!$response->is_success) {
    exitProgram(UNKNOWN, "Error : ".$response->status_line);
}
if (!defined($response->content) || $response->content eq "") {
    exitProgram(UNKNOWN, "Cannot find data in HTTP Response or empty content returned");
}

use constant {
    CLIENT => 1,
    HWD => 4,
    CTRL_ENABLED => 9,
    STATE => 12,
    STATE_INFO => 13,
    DATE => 14,
    EVENT_USER_LEVEL => 15,
    MSG_SHORT_SHORT => 16,
    MSG_SHORT => 17,
    MSG_LONG => 18,
    TRIGRAMME => 21,
    HOST_PREFIX => 22,
};
my %errors = (
    WARNING => 0,
    CRITICAL => 0,
    UNKNOWN => 0,
    "format" => 0
);
my @errorMessages = ();
my $line = 0;
$line = 0;
my %checkEmptyFields = ("Contrôle actif" => CTRL_ENABLED, "Etat" => STATE,  "Détail" => STATE_INFO,
    "Date" => DATE, "Trigramme" => TRIGRAMME, "Host Centreon" => HOST_PREFIX);
#my %distinctPrefix = ();
my $count = 1;
foreach(split("\n", $response->content)) {
    my @cols = split(/\t/, $_);
    $line++;
    # filter on RRB and DJIIDO on column 2 + exclude CREABOX on column 5
    if (!defined($cols[CLIENT]) || $cols[CLIENT] !~ /^RRB|DJIIDO$/
        || !defined($cols[HWD])  || $cols[HWD] eq "CREABOX") {
        next;
    }
    $count++;
    # check if mandatory fields are empty
    my $err = "";
    while (my ($key, $val) = each(%checkEmptyFields)) {
        if (!defined($cols[$val]) || $cols[$val] =~ /^\s*$/) {
            $err .= " - ".$key.": N/A";
        }
    }
    if ($cols[STATE] ne "" && $cols[STATE] ne "ok" && $cols[STATE] !~ /^pb/i) {
        $err .= " - Etat: ".$cols[STATE];
    }
    my $moreDetail = "";
    my @additionnalInfos = (MSG_SHORT_SHORT, MSG_SHORT, MSG_LONG);
    foreach(@additionnalInfos) {
        my $additionnalInfo = (defined($cols[$_]) && $cols[$_] ne "" ? $cols[$_] : undef);
        if (defined($additionnalInfo) && $cols[STATE_INFO] !~ /$additionnalInfo/ && $moreDetail !~ /$additionnalInfo/) {
            $moreDetail .= " ".$additionnalInfo;
        }
    }
    #if ($cols[DATE] =~ /^([\d]{4})-([\d]{2})-([\d]{2}) ([\d]{2}):([\d]{2}):([\d]{2})$/) {
    #    $cols[DATE] = timelocal(int($6),int($5),int($4),int($3), int($2) - 1,int($1));
    #} else {
    #    $err .= " - format de date incorrect: ".$cols[DATE].""; 
    #}
    #if ($err ne "") {
    #    $err =~ s/^ \- //;
    #    push(@errorMessages, "Ligne ".$line.": ".$err);
    #    $errors{format}++;
    #    next;
    #}
	my $serviceState = OK;
    #if ($cols[CTRL_ENABLED] eq "0") {
    #    $serviceState = UNKNOWN;
    #    $errors{UNKNOWN}++;
    #} elsif (lc($cols[STATE]) ne "ok" && defined($cols[EVENT_USER_LEVEL]) && $cols[EVENT_USER_LEVEL] > 4) {
    #    $serviceState = CRITICAL;
    #    $errors{CRITICAL}++;
    #} elsif (lc($cols[STATE]) ne "ok" && defined($cols[EVENT_USER_LEVEL]) && $cols[EVENT_USER_LEVEL] > 2) {
    #    $serviceState = WARNING;
    #    $errors{WARNING}++;
    #} 
	
	#Si CTRL_ENABLED différent de 1 Alors on check pas la date et le serviceState renvoie UNKNOWN
		if ($cols[CTRL_ENABLED] ne "1")
	{
		$serviceState = UNKNOWN;
        $errors{UNKNOWN}++;
	} else { 
		# Cad CTRL_ENABLED = 1
		if ($cols[DATE] =~ /^([\d]{4})-([\d]{2})-([\d]{2}) ([\d]{2}):([\d]{2}):([\d]{2})$/) {
        $cols[DATE] = timelocal(int($6),int($5),int($4),int($3), int($2) - 1,int($1));
		} else {
			$err .= " - format de date incorrect: ".$cols[DATE].""; 
		}
		if ($err ne "") {
			$err =~ s/^ \- //;
			push(@errorMessages, "Ligne ".$line.": ".$err);
			$errors{format}++;
			next;
		} elsif (lc($cols[STATE]) ne "ok" && defined($cols[EVENT_USER_LEVEL]) &&defined($cols[MSG_LONG]) && $cols[MSG_LONG] =~ /La puissance renvoyée par l'équipement est inférie/i) {
                        $serviceState = WARNING;
                        $errors{WARNING}++;
		} elsif (lc($cols[STATE]) ne "ok" && defined($cols[EVENT_USER_LEVEL]) && $cols[EVENT_USER_LEVEL] > 4) {
			$serviceState = CRITICAL;
			$errors{CRITICAL}++;
		} elsif (lc($cols[STATE]) ne "ok" && defined($cols[EVENT_USER_LEVEL]) && $cols[EVENT_USER_LEVEL] > 2) {
			$serviceState = WARNING;
			$errors{WARNING}++;
		}
	} 
    $cols[HOST_PREFIX] =~ s/([\w']+)/\u\L$1/g;
    $cols[HOST_PREFIX] =~ s/Djiido/DJIIDO/;
    $cols[HOST_PREFIX] =~ s/Rrb/RRB/;
    $cols[HOST_PREFIX] =~ s/\+//g;
    $cols[HOST_PREFIX] =~ s/\s+/\-/g;
    $cols[HOST_PREFIX] =~ s/\-+$//g;

    my $cmd = "[".$cols[DATE]."] PROCESS_SERVICE_CHECK_RESULT;FM-".$cols[HOST_PREFIX]."_".$cols[TRIGRAMME].";".$options->{service}.";".$serviceState.";".
        "Etat:".$cols[STATE].", Message:".$cols[STATE_INFO].", Sévérité:".($cols[EVENT_USER_LEVEL] ne "" ? $cols[EVENT_USER_LEVEL] : "N/A").
        ", Contrôle actif:".($cols[CTRL_ENABLED] ? "Oui" : "Non").
        ($moreDetail ne "" ? ", Informations additionnelles: ".$moreDetail : "");
    print "EXTERNAL COMMAND SENT: ".$cmd."\n" if $options->{'verbose'};
    my $centEngine = $options->{centengine};
    `/usr/bin/printf \"$cmd\n\" >> $centEngine`;
}
my $output = "Evénements traités: critiques:".$errors{CRITICAL}." - warnings:".$errors{WARNING}.
    " - inconnus:".$errors{UNKNOWN}." - Erreurs de format de données:".$errors{format}.
    " - total: ".$count."\n";
foreach(@errorMessages) {
    $output .= $_."\n";
}
print $output;
#while(my ($key, $val) = each(%distinctPrefix)) {
#    print $key."\n";
#}
exit ($errors{format} ? CRITICAL : OK);
