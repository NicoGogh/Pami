#!/usr/bin/perl

use strict;
use warnings;
use Getopt::Long;

my %OPTION = (
    "host"		=> undef,
    'help'		=> undef,		'warning'	=> '5',		'critical' => '10',
    'display'		=> 0,			'min'		=> 0,		'max' => 0,
    'output'		=> 'The value is %f',	'metric'	=>'value', 	'unit' => 'nounit', 'divide' => 1
);

my %ERRORS = ('OK' => 0, 'WARNING' => 1, 'CRITICAL' => 2, 'UNKNOWN' => 3);

sub print_help ();
sub print_usage ();

Getopt::Long::Configure('bundling');
GetOptions
    (
    "H|hostname|host=s"                 => \$OPTION{'host'},
    "k|kpi=s"                 		=> \$OPTION{'kpi'},
    "m|metric=s"              		=> \$OPTION{'metricsname'},
    "u|unit=s"              		=> \$OPTION{'unit'},
    "w|warning=s"                 	=> \$OPTION{'warning'},
    "c|critical=s"                 	=> \$OPTION{'critical'},
    "debug"                 		=> \$OPTION{'debug'}
);

my $dir	= "/var/lib/centreon/statistics/HC4/";
my $file	= "HC4-OPTR-CLASSE_C.sta";
my $line;

my $warning	= $OPTION{'warning'};
my $critical	= $OPTION{'critical'};

my $output;
my $perf;
my $prefix	= '';
my $unit	= $OPTION{'unit'};
my $metricsname = $OPTION{'metricsname'};
my $min 	= $OPTION{'min'};
my $max 	= $OPTION{'max'};
my $returnValue;
my $pattern;
my $i =0;
my %kp;
my @key;
my $perfdata;
my @value;
my %status;
my $flag_o;my $flag_w;my $flag_c;

if ($critical < $warning){
    print "ERROR: (--critical) must be superior to (--warning)\n";
    exit $ERRORS{'UNKNOWN'};
}

#############
# Compteurs :
#
my @kpi;
my @kpi_1;
my @kpi_2;

open(FILEREF,$dir.$file) || die ("Erreur d'ouverture de FILEREF");

while (<FILEREF>) {
  $line = $_;
  chomp($line);                         # on retire le dernier caractere si c'est un retour chariot

  if($i == 2) {
   #print $line."\n";
   @kpi_1 = $line =~ /(CI)  = (.*?) (CD)  = (.*?) (CA)  = (.*?)$/;

  } elsif($i == 3) {
   #print $line."\n";
   @kpi_2 = $line =~ /(CT)  = (.*?) (CC)  = (.*?) (CV)  = (.*?)$/;
  }
$i++;
}

@kpi = (@kpi_1, @kpi_2);

for($i=0;$i<12;$i++) {
  $kpi[$i] =~ s/\s+//g;
}

close(FILEREF);

%kp = ($kpi[0]	=> $kpi[1],
	$kpi[2] => $kpi[3],
	$kpi[4] => $kpi[5],
	$kpi[6] => $kpi[7],
	$kpi[8] => $kpi[9],
	$kpi[10] => $kpi[11]
);
@key = ($kpi[0], $kpi[2], $kpi[4], $kpi[6], $kpi[8], $kpi[10]);
@value = ($kpi[1], $kpi[3], $kpi[5], $kpi[7], $kpi[9], $kpi[11]);
$unit = "E";
$output = "KPI CLASSE C (Erlang) ";

foreach $i (@key) {

  $perfdata = $kp{$i};
  #print $i.": ".$perfdata."\n";
  if( $perfdata ne "" ) {
  if ($perfdata < $warning ) {
    $status{$i} = "OK";
    $flag_o = 1;
    #exit $ERRORS{$status};

  } elsif ( $perfdata >= $warning && $perfdata < $critical ) {
    $status{$i} = "WARNING";
    $flag_w = 1;
    #exit $ERRORS{$status};

  } elsif ($perfdata >= $critical) {
    $status{$i} = "CRITICAL";
    $flag_c = 1;
    #exit $ERRORS{$status};

  }
  }

  $output .= "- $i: $kp{$i} ".$unit." ";
  $perf .= $i."=".$perfdata.$unit.";".$warning.";".$critical.";".$min.";".$max." ";

#if ($perfdata < $warning ) {
#  printf("OK :".$output."|".$metricsname_1."=".$perfdata_1.$unit.";".$warning.";".$critical.";".$min.";".$max." ".$metricsname_2."=".$perfdata_2.$unit.";".$warning.";".$critical.";".$min.";".$max."\n",$returnValue_1, $returnValue_2);
#  $status = "OK";
#  exit $ERRORS{$status};

#} elsif ( ($perfdata_1 >= $warning && $perfdata_1 < $critical) || ($perfdata_2 >= $warning && $perfdata_2 < $critical) ) {
#  printf("WARNING :".$output."|".$metricsname_1."=".$perfdata_1.$unit.";".$warning.";".$critical.";".$min.";".$max." ".$metricsname_2."=".$perfdata_2.$unit.";".$warning.";".$critical.";".$min.";".$max."\n",$returnValue_1, $returnValue_2);
#  $status = "WARNING";
#  exit $ERRORS{$status};

#} elsif ($perfdata_1 >= $critical || $perfdata_2 >= $critical) {
#  printf("CRITICAL :".$output."|".$metricsname_1."=".$perfdata_1.$unit.";".$warning.";".$critical.";".$min.";".$max." ".$metricsname_2."=".$perfdata_2.$unit.";".$warning.";".$critical.";".$min.";".$max."\n",$returnValue_1, $returnValue_2);
#  $status = "CRITICAL";
#  exit $ERRORS{$status};

#}
}

if( $flag_c ) {
  printf("CRITICAL :".$output."|".$perf."\n");
  exit $ERRORS{'CRITICAL'};

}elsif( $flag_w ) {
  printf("WARNING :".$output."|".$perf."\n");
  exit $ERRORS{'WARNING'};

}else {
  printf("OK :".$output."|".$perf."\n");
  exit $ERRORS{'OK'};

}


if($OPTION{'debug'}) {
  foreach $i (@key) {
    print ("$i = $kp{$i} - Statut: $status{$i}\n");
  }
}

