#! /usr/bin/perl -w
################################################################################
# Copyright 2004-2011 MERETHIS
# Centreon is developped by : Julien Mathis and Romain Le Merlus under
# GPL Licence 2.0.
# 
# This program is free software; you can redistribute it and/or modify it under 
# the terms of the GNU General Public License as published by the Free Software 
# Foundation ; either version 2 of the License.
# 
# This program is distributed in the hope that it will be useful, but WITHOUT ANY
# WARRANTY; without even the implied warranty of MERCHANTABILITY or FITNESS FOR A 
# PARTICULAR PURPOSE. See the GNU General Public License for more details.
# 
# You should have received a copy of the GNU General Public License along with 
# this program; if not, see <http://www.gnu.org/licenses>.
# 
# Linking this program statically or dynamically with other modules is making a 
# combined work based on this program. Thus, the terms and conditions of the GNU 
# General Public License cover the whole combination.
# 
# As a special exception, the copyright holders of this program give MERETHIS 
# permission to link this program with independent modules to produce an executable, 
# regardless of the license terms of these independent modules, and to copy and 
# distribute the resulting executable under terms of MERETHIS choice, provided that 
# MERETHIS also meet, for each linked independent module, the terms  and conditions 
# of the license of that module. An independent module is a module which is not 
# derived from this program. If you modify this program, you may extend this 
# exception to your version of the program, but you are not obliged to do so. If you
# do not wish to do so, delete this exception statement from your version.
# 
# For more information : contact@centreon.com
# 
# SVN : $URL: http://svn.centreon.com/trunk/plugins-2.x/src/check_centreon_snmp_traffic $
# SVN : $Id: check_centreon_snmp_traffic 11631 2011-02-08 17:02:51Z shotamchay $
#
####################################################################################
# Modified version: 	Emmanuel CHANSON (emmanuelchanson_at_gmail_dot_com)
# Date:			2012-08-01
# Version:		1.0
#
####################################################################################
#
# Script init
# Usage: ./opt_check_centreon_snmp_traffic_A4100_connection_multi -H 10.2.0.14 -C public -v 2c -n -i "888" -w 80 -c 90 -T 1000000 -d ifIndex -t traffic -e 1000000 --64-bits

use strict;
no strict 'refs';
use Net::SNMP qw(:snmp oid_lex_sort);
use FindBin;
use lib "$FindBin::Bin";
use lib "/usr/lib/nagios/plugins";
use utils qw($TIMEOUT %ERRORS &print_revision &support);
if (eval "require centreon" ) {
    use centreon qw(get_parameters);
    use vars qw(%centreon);
    %centreon=get_parameters();
} else {
	print "Unable to load centreon perl module\n";
    exit $ERRORS{'UNKNOWN'};
}
use vars qw($PROGNAME);
use Getopt::Long;
use vars qw($opt_V $opt_h $opt_P $opt_64bits $opt_v $opt_C $opt_b $opt_k $opt_u $opt_p $opt_H $opt_D $opt_i $opt_n $opt_w $opt_c $opt_s $opt_T $opt_a $opt_r $opt_S $opt_t $opt_d  $opt_e $opt_e_warning $opt_e_critical);

# Plugin var init

my($proc, $proc_run, @test, $row, @laste_values, $last_check_time, @last_values, $update_time, $db_file);

$PROGNAME = "$0";
sub print_help ();
sub print_usage ();

Getopt::Long::Configure('bundling');
GetOptions
    ("h"   => \$opt_h, "help"         => \$opt_h,
     "u=s"   => \$opt_u, "username=s" => \$opt_u,
     "p=s"   => \$opt_p, "password=s" => \$opt_p,
     "P=s"   => \$opt_P, "--snmp-port=s" => \$opt_P,
     "k=s"   => \$opt_k, "key=s"      => \$opt_k,
     "s"   => \$opt_s, "show"         => \$opt_s,
     "V"   => \$opt_V, "version"      => \$opt_V,
     "i=s" => \$opt_i, "interface=s"  => \$opt_i,
     "64-bits" => \$opt_64bits,
     "n"   => \$opt_n, "name"         => \$opt_n,
     "v=s" => \$opt_v, "snmp=s"       => \$opt_v,
     "C=s" => \$opt_C, "community=s"  => \$opt_C,
     "b=s" => \$opt_b, "bps=s"        => \$opt_b,
     "w=s" => \$opt_w, "warning=s"    => \$opt_w,
     "c=s" => \$opt_c, "critical=s"   => \$opt_c,
     "T=s" => \$opt_T, "r"            => \$opt_r,
     "S" => \$opt_S,
     "a=s" => \$opt_a, "cache=s"	  => \$opt_a,
     "H=s" => \$opt_H, "hostname=s"   => \$opt_H,
     "t=s" => \$opt_t, "type=s"    => \$opt_t,
     "D" => \$opt_D, "debug"    => \$opt_D,
 	 "e=s" => \$opt_e, "limit_eir=s" => \$opt_e,
     "d=s" => \$opt_d, "desc=s"    => \$opt_d);

if ($opt_V) {
    print_revision($PROGNAME,'$Revision: 1.2 $');
  	exit $ERRORS{'OK'};
}

if ($opt_h) {
    print_help();
    exit $ERRORS{'OK'};
	Getopt::Long::Configure('bundling');
}

##################################################
#####      Verify Options
##

if (!$opt_H) {
	print_usage();
	exit $ERRORS{'OK'};
}
my $snmp = "1";
if ($opt_v && $opt_v =~ /^[0-9]/) {
	$snmp = $opt_v;
}

if ($snmp eq "3") {
if (!$opt_u) {
print "Option -u (--username) is required for snmpV3\n";
exit $ERRORS{'OK'};
}
if (!$opt_p && !$opt_k) {
print "Option -k (--key) or -p (--password) is required for snmpV3\n";
exit $ERRORS{'OK'};
}elsif ($opt_p && $opt_k) {
print "Only option -k (--key) or -p (--password) is needed for snmpV3\n";
exit $ERRORS{'OK'};
}
}

if ($opt_n && !$opt_i) {
    print "Option -n (--name) need option -i (--interface)\n";
    exit $ERRORS{'UNKNOWN'};
}

if (!$opt_C) {
$opt_C = "public";
}

if (!$opt_i) {
$opt_i = 2;
}

$opt_a = 3 if (!$opt_a);

if (!$opt_b) {
$opt_b = 95;
}
if (!defined($opt_P)) {
	$opt_P = 161;
}
if ($opt_b =~ /([0-9]+)/) {
my $bps = $1;
}
my $critical = 95;
if ($opt_c && $opt_c =~ /[0-9]+/) {
printf("opt_c : ".$opt_c."\n"); #GAEL
$critical = $opt_c;
}
my $warning = 80;
if ($opt_w && $opt_w =~ /[0-9]+/) {
printf("opt_w : ".$opt_w."\n"); #GAEL
$warning = $opt_w;
}
my $interface = 0;
if ($opt_i =~ /([0-9]+)/ && !$opt_n){
    $interface = $1;
} elsif (!$opt_n) {
    print "Unknown -i number expected... or it doesn't exist, try another interface - number\n";
    exit $ERRORS{'UNKNOWN'};
}

if ($critical <= $warning){
    print "(--crit) must be superior to (--warn)";
    print_usage();
    exit $ERRORS{'OK'};
}
if ($opt_64bits && $snmp !~ /2c/) {
        print "Error : Usage : SNMP v2c is required with option --64-bits\n";
        exit $ERRORS{'UNKNOWN'};
}
if (defined ($opt_64bits)) {
      if (eval "require bigint") {
        use bigint;
      } else  { print "ERROR : Need bigint module for 64 bit counters\n"; exit $ERRORS{"UNKNOWN"}}
}
if (!$opt_t) {
    print "Unknown -t value\n";
    exit $ERRORS{'UNKNOWN'};
}

my @limit_eir;
my $opt_e_warning;
my $opt_e_critical;
 
if ( $opt_e) {
  @limit_eir = split(/,/, $opt_e);
  # printf("warning : ".$limit_eir[0]." & critical : ".$limit_eir[1]."\n");
  $opt_e_warning = $limit_eir[0];
  $opt_e_critical = $limit_eir[1];
}

# HACK OPT
my $OID_DESC;
if (defined ($opt_d)) {
    if($opt_d =~ /ifDescr/) {
	$OID_DESC = $centreon{MIB_ATRICA_A4100}{OID_CONDESC};
    } elsif($opt_d =~ /ifIndex/) {
	$OID_DESC = $centreon{MIB_ATRICA_A4100}{OID_CONDESC};
    } elsif($opt_d =~ /ifName/) {
        $OID_DESC = $centreon{MIB_ATRICA_A4100}{IF_NAME};
    } elsif($opt_d =~ /ifAlias/) {
        $OID_DESC = $centreon{MIB_ATRICA_A4100}{IF_ALIAS};
    }
}
# printf("OID DESC : ".$OID_DESC."\n");
# FIN HACK OPTuu

#################################################
#####            Plugin snmp requests
##

#my $OID_OPERSTATUS =$centreon{MIB_ATRICA_A4100}{OID_OPERSTATUS};
##my @operstatus = ("up","down","testing", "unknown", "dormant", "notPresent", "lowerLayerDown");
#my @operstatus = ("NA", "off","systemBusy","dependencyBusy", "inService", "alterInService", "failed", "mainInServiceViaCoreLinkProtec", "lterInServiceViaCoreLinkProtec");

my $OID_OPERSTATUS =$centreon{MIB_ATRICA_A4100}{OID_CONOPERSTATUS};
my @operstatus = ("up","down","oneWay", "twoWay", "fastProtected", "failed");
# up (1)-  Main ingress and egress LSPs are configured, hello protocol is activated.
# down (2) - Main ingress and egress LSPs are NOT configured.
# oneWay (3) - LSP is configured only in one way, ingress or egress, hello is not valid.
# twoWay (4) - Main ingress and egress LSPs are configured, hello is not valid or not activated.
# fastProtected(5) - means main path is currently using

# create a SNMP session
my ($session, $error);
if ($snmp eq "1" || $snmp =~ /2/) {
	($session, $error) = Net::SNMP->session(-hostname => $opt_H, -community => $opt_C, -version => $snmp, -port => $opt_P);
	if (!defined($session)) {
	    print("UNKNOWN: SNMP Session : $error\n");
	    exit $ERRORS{'UNKNOWN'};
	}
} elsif ($opt_k) {
    ($session, $error) = Net::SNMP->session(-hostname => $opt_H, -version => $snmp, -username => $opt_u, -authkey => $opt_k, -port => $opt_P);
	if (!defined($session)) {
	    print("UNKNOWN: SNMP Session : $error\n");
	    exit $ERRORS{'UNKNOWN'};
	}
} elsif ($opt_p) {
    ($session, $error) = Net::SNMP->session(-hostname => $opt_H, -version => $snmp,  -username => $opt_u, -authpassword => $opt_p, -port => $opt_P);
	if (!defined($session)) {
	    print("UNKNOWN: SNMP Session : $error\n");
	    exit $ERRORS{'UNKNOWN'};
	}
}
$session->translate(Net::SNMP->TRANSLATE_NONE) if (defined($session));
$session->max_msg_size(8000);


# HACK OPT - traffic type
my $cacheFile = "/var/lib/centreon/centplugins/connection_cache_".$opt_H;
my $result;
my $mustCreateFile = 0;
#my $row;
my $countLine;

#
# Cache File exists, lets read it
#
if (-e $cacheFile) {
    open(FILE,"<".$cacheFile);
    $countLine = 0;
    while ($row = <FILE>){
        if (!$countLine) {
            my $deltaTime = time() -  $row;
            if ($deltaTime > ($opt_a * 3600)) {
                $mustCreateFile = 1;
            }
        }
        $countLine++;
    }
    close(FILE);
}
else {
    $mustCreateFile = 1;
}

if ($mustCreateFile) {
    $result = $session->get_table(Baseoid => $OID_DESC);
    if (defined($result)) {
	    unless (open(FILE,">".$cacheFile)){
	        print "Check mod for temporary file : ".$cacheFile."...\n";
	        exit $ERRORS{"UNKNOWN"};
	    }
	    my $currentTime = time();
	    print FILE $currentTime."\n";
	    foreach my $key (oid_lex_sort(keys %$result)) {
		   	my @oid_list = split (/\./,$key);
		   	my $interfaceIndex = pop (@oid_list);
		if( $opt_d =~ /ifIndex/ ) {
	          print FILE $interfaceIndex.";".$interfaceIndex."\n";
		} else {
	          print FILE $interfaceIndex.";".$result->{$key}."\n";
		}
	    }
	    close(FILE);
    } else {
        if (!$result) {
           printf("ERROR: Cannot get SNMP info : %s", $session->error);
           exit $ERRORS{'UNKNOWN'};
        }
    }
}

################################################################
# Getting interface using its name instead of its oid index
if ($opt_n) {
	if ($opt_r){
	    if (!-e $cacheFile) {
            printf("ERROR: Could not open " . $cacheFile);        
            exit $ERRORS{'UNKNOWN'};
        }
        
        open(FILE,"<".$cacheFile);
        $countLine = 0;
        while ($row = <FILE>){
            if ($countLine) {
                my @resLine = split(/\;/, $row);                
                if ($resLine[1] =~ m/$opt_i/) {    	   	 	
                    $interface = $resLine[0];
                }
            }
            $countLine++;
        }
        close(FILE);
	} else {		
		if (!-e $cacheFile) {
        	printf("ERROR: Could not open " . $cacheFile);
        	exit $ERRORS{'UNKNOWN'};
        }
        
        open(FILE,"<".$cacheFile);
        $countLine = 0;
        while ($row = <FILE>) {
            if ($countLine) {
                my @resLine = split(/\;/, $row);            
                $resLine[1] =~ s/\x00//g;
                $resLine[1] =~ s/\n//g;
                if ($resLine[1] eq $opt_i) {
                    $interface = $resLine[0];
                }
            }
            $countLine++;
        }
        close(FILE);
	}
}

my ($OID_IN, $OID_OUT, $OID_SPEED, $OID_SPEED_BASE);

my %KPI=();
my $n_kpi;

#$KPI{"0"}{"Desc"}	= "In_CIR";
#$KPI{"1"}{"Desc"}	= "In_EIR";
#$KPI{"2"}{"Desc"}	= "In_Disc_EIR";
#$KPI{"3"}{"Desc"}	= "Out_CIR";
#$KPI{"4"}{"Desc"}	= "Out_EIR";

$KPI{"0"}{"Oid"}	= "OID_ING_CIR_64";
$KPI{"1"}{"Oid"}	= "OID_ING_EIR_64";
$KPI{"2"}{"Oid"}	= "OID_ING_DISC_EIR_64";
$KPI{"3"}{"Oid"}	= "OID_EG_CIR_64";
$KPI{"4"}{"Oid"}	= "OID_EG_EIR_64";

#######
# Test
#
#my $desc;
#my $val;
#foreach $desc (sort keys %KPI) {
#    #print "$desc\t->$KPI{$desc}\n";
#  foreach $val (keys %{$KPI{$desc}} ) {
#    print "$desc\t->$val\t->$KPI{$desc}{$val}\n";
#  }
#}
######

my $kpi;
my $n = 0;
my $OID_INDEX;

if ($opt_t =~ /traffic/) {
if ($opt_64bits) {

foreach $kpi (sort keys %KPI) {
  foreach $OID_INDEX (keys %{$KPI{$kpi}} ) {
  #foreach $OID_INDEX ( grep {defined $KPI{$kpi}{"Oid"}} keys %{$KPI{$kpi}} ) {
    if (defined ($opt_D)) {
	print "OID: $n - $KPI{$kpi}{$OID_INDEX}\n";
    }
    ${"OID_KPI_$n"}	= $centreon{MIB_ATRICA_A4100}{$KPI{$kpi}{$OID_INDEX}}.".".$interface;
    ${"OID_SPEED_$n"}	= $centreon{MIB_ATRICA_A4100}{OID_CIR}.".".$interface;
  }
  #print $n."-".${"OID_KPI_$n"}."\n";
  $n++;
}
$n_kpi = $n;

    	$OID_IN =$centreon{MIB_ATRICA_A4100}{OID_ING_FWD_64}.".".$interface;
        $OID_OUT = $centreon{MIB_ATRICA_A4100}{OID_EG_FWD_64}.".".$interface;

	$OID_SPEED = $centreon{MIB_ATRICA_A4100}{OID_CIR}.".".$interface;
	$OID_SPEED_BASE = $centreon{MIB_ATRICA_A4100}{OID_CIR};
} else {
    	$OID_IN =$centreon{MIB2}{IF_IN_OCTET}.".".$interface;
	$OID_OUT = $centreon{MIB2}{IF_OUT_OCTET}.".".$interface;
	$OID_SPEED = $centreon{MIB2}{IF_SPEED}.".".$interface;
	$OID_SPEED_BASE = $centreon{MIB2}{IF_SPEED};
}
} elsif ($opt_t =~ /error/) {
        $OID_IN =$centreon{MIB2}{IF_IN_ERROR}.".".$interface;
        $OID_OUT = $centreon{MIB2}{IF_OUT_ERROR}.".".$interface;
        $OID_SPEED = $centreon{MIB2}{IF_SPEED}.".".$interface;
        $OID_SPEED_BASE = $centreon{MIB2}{IF_SPEED};
} elsif ($opt_t =~ /discard/) {
        $OID_IN =$centreon{MIB2}{IF_IN_DISCARD}.".".$interface;
        $OID_OUT = $centreon{MIB2}{IF_OUT_DISCARD}.".".$interface;
        $OID_SPEED = $centreon{MIB2}{IF_SPEED}.".".$interface;
        $OID_SPEED_BASE = $centreon{MIB2}{IF_SPEED};
} elsif ($opt_t =~ /broadcast/) {
        $OID_IN =$centreon{MIB2}{IF_IN_BROADCAST}.".".$interface;
        $OID_OUT = $centreon{MIB2}{IF_OUT_BROADCAST}.".".$interface;
        $OID_SPEED = $centreon{MIB2}{IF_SPEED}.".".$interface;
        $OID_SPEED_BASE = $centreon{MIB2}{IF_SPEED};
}


# Get desctiption table

if ($opt_s) {
    if (!-e $cacheFile) {
        $result = $session->get_table(Baseoid => $OID_DESC);
        if (defined($result)) {
            unless (open(FILE,">".$cacheFile)){
                print "Check mod for temporary file : ".$cacheFile."...\n";
                exit $ERRORS{"UNKNOWN"};
            }
            my $currentTime = time();
            print FILE $currentTime."\n";
            foreach my $key (oid_lex_sort(keys %$result)) {
                my @oid_list = split (/\./,$key);
                my $interfaceIndex = pop (@oid_list);
                print FILE $interfaceIndex.";".$result->{$key}."\n";
            }
            close(FILE);
        }
    }
    
    if (!-e $cacheFile) {
        printf("ERROR: Could not open " . $cacheFile);        
        exit $ERRORS{'UNKNOWN'};
    }
    open(FILE,"<".$cacheFile);
    $countLine = 0;
    while ($row = <FILE>){
        if ($countLine) {
            my @resLine = split(/\;/, $row);            
            my $index = $resLine[0];
            my $interface_status = $session->get_request(-varbindlist => [$OID_OPERSTATUS.".".$index]);
            $resLine[1] =~ s/\x00//g;
            $resLine[1] =~ s/\n//g;
            print "Interface ". $index . " :: " . $resLine[1] . " :: ".$operstatus[$interface_status->{$OID_OPERSTATUS.".".$index} - 1];
			if ($opt_S) {
				my $link_speed = $session->get_request(-varbindlist => [$OID_SPEED_BASE.".".$index]);
				if (!defined($link_speed)) {
					printf("ERROR: Interface Speed Request : %s", $session->error);
					exit $ERRORS{'UNKNOWN'};
				}
				my $unit = "bit/s";
				my $speed = $link_speed->{$OID_SPEED_BASE.".".$index};
				print " :: speed ".$speed." ".$unit."\n";
			} else {
				print "\n";
			}
        }
        $countLine++;
    }
    close(FILE);
	exit $ERRORS{'OK'};
}

my $interface_status = $session->get_request(-varbindlist => [$OID_OPERSTATUS.".".$interface]);
if (!$interface_status) {
    printf("ERROR: Interface Status Request : %s", $session->error);
	exit $ERRORS{'UNKNOWN'};
}
if ($operstatus[$interface_status->{$OID_OPERSTATUS.".".$interface} - 1] ne "up") {
    print "Error : interface is not ready - status : ".$operstatus[$interface_status->{$OID_OPERSTATUS.".".$interface} - 1]."\n";
print $operstatus[$interface_status->{$OID_OPERSTATUS.".".$interface} - 1]."\n";
	exit $ERRORS{'CRITICAL'};
}


#######  Get IN bytes

for($n=0;$n<$n_kpi;$n++) {

  # print $n."-".${"OID_KPI_$n"}."\n";
  $result = $session->get_request(-varbindlist => [ ${"OID_KPI_$n"} ]);
  if (!defined($result)) {
    printf("ERROR: Counter :  %s", $session->error);
    if ($opt_n) { print " - You must specify interface name when option -n is used";}
    print ".\n";
    $session->close;
    exit $ERRORS{'UNKNOWN'};
  }
  if ( $opt_t =~ /traffic/ ) {
    $KPI{"$n"}{"Counter"} = $result->{ ${"OID_KPI_$n"} } * 8;
    if (defined ($opt_D)) {
	print "Counter: $n - ".$KPI{"$n"}{"Counter"}."\n";
    }
  } else {
    if (defined ($opt_D)) {
        $KPI{"$n"}{"Counter"} = $result->{ ${"OID_KPI_$n"} };
    }
  }

}

#######  Get SPEED of interface

my $speed_card;
$result = $session->get_request(-varbindlist => [$OID_SPEED]);
if (!$result) {
    printf("ERROR: Interface Speed : %s", $session->error);
    if ($opt_n) { print " - You must specify interface name when option -n is used";}
    print ".\n";
    $session->close;
    exit $ERRORS{'UNKNOWN'};
}

if (defined($opt_T)){
	#$speed_card = $opt_T * 1000000;
	$speed_card = $opt_T * 1000;
} else {
	$speed_card = $result->{$OID_SPEED};
	if (!$speed_card && !defined($opt_T)) {
	    print "Error : Card speed is null, check command options\n";
	    exit $ERRORS{'UNKNOWN'};
	}
}

for($n=0;$n<$n_kpi;$n++) {

  $result = $session->get_request(-varbindlist => [ ${"OID_SPEED_$n"} ]);
  if (!$result) {
    printf("ERROR: Interface Speed : %s", $session->error);
    if ($opt_n) { print " - You must specify interface name when option -n is used";}
    print ".\n";
    $session->close;
    exit $ERRORS{'UNKNOWN'};
  }

  if (defined($opt_T)){
        #$KPI{"$n"}{"Speed"} = $opt_T * 1000000;
        $KPI{"$n"}{"Speed"} = $opt_T * 1000;
  } else {
        $KPI{"$n"}{"Speed"}= $result->{ ${"OID_SPEED_$n"} };
        if ( !$KPI{"$n"}{"Speed"} && !defined($opt_T)) {
            print "Error : Card speed is null, check command options\n";
            exit $ERRORS{'UNKNOWN'};
        }
  }
  if (defined ($opt_D)) {
    print "Speed: $n - ".$KPI{"$n"}{"Speed"}."\n";
  }

}
#############################################
#####          Plugin return code
##

for($n=0;$n<$n_kpi;$n++) {
  $KPI{"$n"}{"last_counter"} = 0;
}

my $flg_created = 0;

if (-e "/var/lib/centreon/centplugins/".$opt_t."_con-".$interface."_".$opt_H) {
    open(FILE,"<"."/var/lib/centreon/centplugins/".$opt_t."_con-".$interface."_".$opt_H);
    while($row = <FILE>){
		@last_values = split(":",$row);
		$last_check_time = $last_values[0];
		for($n=0;$n<$n_kpi;$n++) {
		  $KPI{"$n"}{"LastCounter"} = $last_values[$n+1];
		  if (defined ($opt_D)) {
		    print "Counter old: $n - ".$KPI{"$n"}{"LastCounter"}."\n";
		  }
		}
		$flg_created = 1;
    }
    close(FILE);
} else {
    $flg_created = 0;
}

$update_time = time();

unless (open(FILE,">"."/var/lib/centreon/centplugins/".$opt_t."_con-".$interface."_".$opt_H)){
    print "Check mod for temporary file : /var/lib/centreon/centplugins/".$opt_t."_con-".$interface."_".$opt_H. " !\n";
    exit $ERRORS{"UNKNOWN"};
}

my $update_file = "$update_time";
for($n=0;$n<$n_kpi;$n++) {
  $update_file .= ":".$KPI{"$n"}{"Counter"};
}
if (defined ($opt_D)) {
  print FILE "FILE: $update_file";
}
print FILE "$update_file";
close(FILE);

if ($flg_created == 0){
    print "First execution : Buffer in creation.... \n";
    exit($ERRORS{"UNKNOWN"});
}

## Bandwith = IN + OUT / Delta(T) = 6 Mb/s
## (100 * Bandwith) / (2(si full duplex) * Ispeed)
## Count must round at 4294967296 
##

# Loop
my @Traffic;
for($n=0;$n<$n_kpi;$n++) {
  $KPI{"$n"}{"Diff"} = $KPI{"$n"}{"Counter"} - $KPI{"$n"}{"LastCounter"};
  if (defined ($opt_D)) {
    print "Counter diff 1: $n - ".$KPI{"$n"}{"Counter"}." - ".$KPI{"$n"}{"LastCounter"}." = ".$KPI{"$n"}{"Diff"}."\n";
  }

  if ( ($KPI{"$n"}{"Diff"} != 0) && defined($KPI{"$n"}{"LastCounter"})) {
        $KPI{"$n"}{"Total"} = 0;
        if ($KPI{"$n"}{"Diff"} < 0){
                $KPI{"$n"}{"Total"} = 4294967296 * 8 - $KPI{"$n"}{"LastCounter"} + $KPI{"$n"}{"Counter"};
        } else {
                $KPI{"$n"}{"Total"} = $KPI{"$n"}{"Diff"};
		if (defined ($opt_D)) {
		  print "Total diff: $n - ".$KPI{"$n"}{"Total"}."\n";
		}
        }
        my $diff = time() - $last_check_time;
	if (defined ($opt_D)) {
	  print "Time diff: $n - ".$diff."\n";
	}
        if ($diff == 0){$diff = 1;}
        $KPI{"$n"}{"Traffic"} = abs( $KPI{"$n"}{"Total"} / $diff );
    	push(@Traffic, $KPI{"$n"}{"Traffic"});
  } else {
    $KPI{"$n"}{"Traffic"} = 0;
  }
  if (defined ($opt_D)) {
    print "Traffic diff: $n - ".$KPI{"$n"}{"Traffic"}."\n";
  }
}


# HACK OPT - traffic type
# Loop
for($n=0;$n<$n_kpi;$n++) {
  if ( $KPI{"$n"}{"Speed"} != 0 && $opt_t =~ /traffic/ ) {
    $KPI{"$n"}{"Usage"} = sprintf("%.1f",( $KPI{"$n"}{"Traffic"} * 100) / $KPI{"$n"}{"Speed"} );
  }
  if (defined ($opt_D)) {
    print "Bandwidth(%): $n - ".$KPI{"$n"}{"Usage"}." %\n";
  }
}

# Loop
for($n=0;$n<$n_kpi;$n++) {
    $KPI{"$n"}{"Prefix"} = "";
    $KPI{"$n"}{"TrafficDisp"} = 0;

  if ( $KPI{"$n"}{"Traffic"} > 1000 ){
    $KPI{"$n"}{"TrafficDisp"} = $KPI{"$n"}{"Traffic"} / 1000;
    $KPI{"$n"}{"Prefix"} = "k";

    if ( $KPI{"$n"}{"Traffic"} > 1000000){
                $KPI{"$n"}{"TrafficDisp"} = $KPI{"$n"}{"Traffic"} / 1000000;
                $KPI{"$n"}{"Prefix"} = "M";
    }

    if ( $KPI{"$n"}{"Traffic"} > 1000000000){
                $KPI{"$n"}{"TrafficDisp"} = $KPI{"$n"}{"Traffic"} / 1000000000;
                $KPI{"$n"}{"Prefix"} = "G";
    }
  }
  push(@Traffic, $KPI{"$n"}{"Traffic"});
}

if ( $speed_card == 0 ) {
    print "CRITICAL: Interface speed equal 0! Interface must be down.|traffic_in=0B/s traffic_out=0B/s\n";
    exit($ERRORS{"CRITICAL"});
}

# Loop
for($n=0;$n<$n_kpi;$n++) {
  if ( $KPI{"$n"}{"Speed"} == 0 ) {
    print "CRITICAL: Interface speed equal 0! Interface must be down.|traffic_in=0B/s traffic_out=0B/s\n";
    exit($ERRORS{"CRITICAL"});
  }

  if (defined ($opt_D)) {
    print "$n - ".$KPI{"$n"}{"Speed"}."\n";
  }
}

#####################################
#        Display result
#


# Loop
my @TrafficDisp;
for($n=0;$n<$n_kpi;$n++) {
  $KPI{"$n"}{"TrafficDisp"} = sprintf("%.1f",abs($KPI{"$n"}{"TrafficDisp"}));
  $KPI{"$n"}{"TrafficRrd"} = sprintf("%.1f",abs($KPI{"$n"}{"Traffic"}));
  $KPI{"$n"}{"TrafficRrd"} =~ s/\./,/g;
  push(@TrafficDisp, $KPI{"$n"}{"TrafficDisp"});

  if (defined ($opt_D)) {
    print "Traffic ori/displayed/rrd: $n - ".$KPI{"$n"}{"Traffic"}." / ".$KPI{"$n"}{"TrafficDisp"}." / ".$KPI{"$n"}{"TrafficRrd"}."\n";
  }

}

# GAEL
# my $in_usage;
# my @KpiDesc = ('In_CIR', 'In_EIR', 'In_Disc_EIR', 'Out_CIR', 'Out_EIR');
# for($n=0;$n<$n_kpi;$n++) {
	# $in_usage=$KPI{"$n"}{"Traffic"};
	# printf("in_usage_$n : ".$in_usage."\n");
	# if ($in_usage > $opt_w) {
		# printf("WARNING : Traffic ".$KpiDesc[$n]." : ".$in_usage." > ".$opt_w*1000000 ."\n");
	# }
# }
#END GAEL

my $status = "OK";
my $in_type;
#if( $opt_t =~ /traffic/ ) {
#if(($in_usage > $warning) ){
#	$status = "WARNING";
#}
#if (($in_usage > $critical) ){
#	$status = "CRITICAL";
#}
#$in_type = " (".$in_usage." %%)";
#} else {
#if(($in_cir_traffic > $warning) ){
#        $status = "WARNING";
#}
#if(($in_cir_traffic > $critical) ){
#        $status = "CRITICAL";
#}
#$in_type = "";
#}

my $warningBit = $warning * $speed_card / 100;
my $criticalBit = $critical * $speed_card / 100;

# HACK OPT
my $unit;
if( $opt_t =~ /traffic/ ) {
  $unit = "Bits/s";
} else {
  $unit = "Packets/s";
}

###########################################
# Creation de la liste pour l affichage
#
my @TrafficListe;
for($n=0;$n<$n_kpi;$n++) {
  push(@TrafficListe, $KPI{"$n"}{"TrafficDisp"});
}
for($n=0;$n<$n_kpi*2;$n++) {
  push(@TrafficListe, $KPI{"$n"}{"Traffic"});
  if (defined ($opt_D)) {
    print "Traffic liste: $n - ".$TrafficListe[$n]."\n";
  }
}

#GAEL
# my @KpiDesc = ('In_CIR', 'In_EIR', 'In_Disc_EIR', 'Out_CIR', 'Out_EIR');
# $in_type = "";

# printf("n_kpi : ".$n_kpi."\n");
# printf("trafficlist_length : ".length(@TrafficListe)."\n");
# for($n=0;$n<$n_kpi;$n++) {
	# printf("KPIDESC_$n : ".$KpiDesc[$n]." / VALUE : ".$KPI{"$n"}{"Traffic"}." / KPI_$n _PREFIX : ".$KPI{"$n"}{"Prefix"}." / UNIT : ".$unit." / IN_TYPE : ".$in_type."\n");
# }

#END GAEL

# Affichage OUPUT

$in_type = "";
my @KpiDesc = ('In_CIR', 'In_EIR', 'In_Disc_EIR', 'Out_CIR', 'Out_EIR');
my $output_display = "Traffic ";
# Loop Display
for($n=0;$n<$n_kpi;$n++) {
  $output_display .= $KpiDesc[$n]." : %s ".$KPI{"$n"}{"Prefix"}.$unit.$in_type." ";
}
if ($opt_S) {
    printf(" - Link Speed : $n - %d", $speed_card);
}

$output_display .= "|";

for($n=0;$n<$n_kpi;$n++) {

  # Gestion des etats
  if( $opt_e && $KpiDesc[$n] eq "Out_EIR" ) {
    
	if( $TrafficListe[$n+5] >= $opt_e_warning ) {
      if (defined ($opt_D)) {
	    print $KpiDesc[$n]." WARNING OUT_EIR - Traffic: ".$TrafficListe[$n+5]." > Seuil W: ".$opt_e_warning."\n";
	  }
	  $status = "WARNING";
    
	}
	
	if( $TrafficListe[$n+5] >= $opt_e_critical ) {
	  if (defined ($opt_D)) {
	    print $KpiDesc[$n]." CRITICAL OUT_EIR - Traffic: ".$TrafficListe[$n+5]." > Seuil C: ".$opt_e_critical."\n";
	  }
	  $status = "WARNING";
    }
  
  }
  
  $output_display .= $KpiDesc[$n]."=%.2f".$unit.";$warningBit;$criticalBit;0;$speed_card ";
}

$output_display .= "\n";

printf( $output_display, @TrafficListe);
if (defined ($opt_D)) {
  print "Status: ".$status."\n";
}
exit($ERRORS{$status});


# Help
sub print_usage () {
    print "\nUsage:\n";
    print "$PROGNAME\n";
    print "   -H (--hostname)   Hostname to query (required)\n";
    print "   -C (--community)  SNMP read community (defaults to public)\n";
    print "                     used with SNMP v1 and v2c\n";
    print "   -v (--snmp_version)  1 for SNMP v1 (default)\n";
    print "                        2 for SNMP v2c\n";
    print "                        3 for SNMP v3\n";
    print "   -P (--snmp-port)  SNMP port (default: 161)\n";
	print "   -k (--key)        snmp V3 key\n";
	print "   -p (--password)   snmp V3 password\n";
	print "   -u (--username)   snmp v3 username \n";
    print "   -s (--show)       Describes all interfaces number (debug mode)\n";
    print "   -i (--interface)  Set the interface number (2 by default)\n";
    print "   -n (--name)       Allows to use interface name with option -i instead of interface oid index\n";
    print "                     (ex: -i \"eth0\" -n, -i \"VMware Virtual Ethernet Adapter for VMnet8\" -n\n";
    print "                     (choose an unique expression for each interface)\n";
    print "   -w (--warn)       Signal strength at which a warning message will be generated\n";
    print "                     (default 80)\n";
    print "   -c (--crit)       Signal strength at which a critical message will be generated\n";
    print "   -T                Set maximum bandwidth\n";
    print "   -S                Show link speed in output\n";
    print "   -V (--version)    Plugin version\n";
    print "   -r                Regexp Match Mode\n";
    print "   -a (--cache)      Updates cache file every n hours instead of doing snmpwalk for every check (default: 3)\n";
    print "   -h (--help)       usage help\n";
    print "   -D (--debug)      usage debug info\n";
}

sub print_help () {
    print "##############################################\n";
    print "#    Copyright (c) 2004-2011 Centreon        #\n";
    print "#    Bugs to http://trac.centreon.com        #\n";
    print "##############################################\n";
    print_usage();
    print "\n";
}
