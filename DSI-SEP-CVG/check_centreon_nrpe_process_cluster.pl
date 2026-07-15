#!/usr/bin/perl -w
#
###############################################
# Version : 0.1
# Date : 2018-07-09
# Author  : Frederic OSVALT
# Changelog :
#
###############################################
#
# Version : 0.2
# Date : 2024-01-09
# Author  : Marc GUEPY
# Changelog : Change lib Path
#	      Use /usr/lib64/nagios/plugins/check_centreon_nrpe3 instead /usr/lib/nagios/plugins/check_centreon_nrpe
###############################################
#

use strict;
use Getopt::Long;
use POSIX qw(strftime);
# use lib "/usr/lib/nagios/plugins";
use lib "/usr/lib64/nagios/plugins";
use utils qw($TIMEOUT %ERRORS &print_revision &support);
use vars qw( $opt_host $opt_remotehost $opt_processname );

Getopt::Long::Configure ('no_ignore_case');
GetOptions(
        "H=s" => \$opt_host,
        "R=s" => \$opt_remotehost,
        "p=s" => \$opt_processname) ||  die  print "Erreur dans les parametres d'option";


#my $resultat_host = `/usr/lib/nagios/plugins/check_centreon_nrpe -H $opt_host -p 5666 -t 30 -u -m 8192 -c CheckServiceState -a "$opt_processname" ShowAll`;
my $resultat_host = `/usr/lib64/nagios/plugins/check_centreon_nrpe3 -H $opt_host -p 5666 -t 30 -u -P 8192 -2 -c check_service -a "service=$opt_processname" show-all`;
my $resultat_host_code = $?;
#my $resultat_remotehost = `/usr/lib/nagios/plugins/check_centreon_nrpe -H $opt_remotehost -p 5666 -t 30 -u -m 8192 -c CheckServiceState -a "$opt_processname" ShowAll`;
my $resultat_remotehost = `/usr/lib64/nagios/plugins/check_centreon_nrpe3 -H $opt_remotehost -p 5666 -t 30 -u -P 8192 -2 -c check_service -a "service=$opt_processname" show-all`;
my $resultat_remotehost_code = $?;


print "Local host : $resultat_host"."Remote host : $resultat_remotehost";

if ($resultat_host_code == 0 || $resultat_remotehost_code == 0) {
        exit($ERRORS{"OK"});
} elsif  ($resultat_host_code == 512 && $resultat_host_code == 512) {
        exit($ERRORS{"CRITICAL"});
} else {
        exit($ERRORS{"UNKNOWN"});
}

