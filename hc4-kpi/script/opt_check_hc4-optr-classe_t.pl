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
    "t|type=s"                 		=> \$OPTION{'tn'},
    "m|metric=s"              		=> \$OPTION{'metricsname'},
    "s|sortie=s"              		=> \$OPTION{'sortie'},
    "u|unit=s"              		=> \$OPTION{'unit'},
    "w|warning=s"                 	=> \$OPTION{'warning'},
    "c|critical=s"                 	=> \$OPTION{'critical'},
    "debug"                 		=> \$OPTION{'debug'}
);

my $dir	= "/var/lib/centreon/statistics/HC4/";
my $file	= "HC4-OPTR-CLASSE_T.sta";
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
my $i =0;
my @key;
my $perfdata;
my @value;
my @status;
my $flag_o;my $flag_w;my $flag_c;

if ($critical < $warning){
    print "ERROR: (--critical) must be superior to (--warning)\n";
    exit $ERRORS{'UNKNOWN'};
}

#############
# Compteurs :
#
my @kpi;
my $l;

open(FILEREF,$dir.$file) || die ("Erreur d'ouverture de FILEREF");

while (<FILEREF>) {
  $line = $_;
  chomp($line);                         # on retire le dernier caractere si c'est un retour chariot

   #print $line."\n";
   #@kpi = $line =~ /(CI)  = (.*?) (CD)  = (.*?) (CA)  = (.*?)$/;
   if( $line =~ m/$OPTION{'tn'}/ ) {
     #print $line."\n";
     $line =~ s/^\s+//g;
     $line =~ s/\s+/;/g;
     @kpi = split(";", $line);
   }
$i++;
}

close(FILEREF);

#for($l=0;$l<@kpi;$l++) {
#  print $kpi[$l]."\n";
#}
if($OPTION{'debug'}) {
  print $kpi[0]." - ".$kpi[1]." - ".$kpi[2]." - ".$kpi[3]." - ".$kpi[4]."\n";
}

#%kp = ($kpi[0]	=> $kpi[1],
#	$kpi[2] => $kpi[3],
#	$kpi[4] => $kpi[5],
#	$kpi[6] => $kpi[7],
#	$kpi[8] => $kpi[9],
#	$kpi[10] => $kpi[11]
#);
$unit = $OPTION{'unit'};
$output = $OPTION{'sortie'};
my @k = ("NA", "I", "D", "A", "T");

#foreach $i (@key) {
for($i=1;$i<@kpi;$i++) {

  $perfdata = $kpi[$i];

  if ($perfdata < $warning ) {
    $status[$i] = "OK";
    $flag_o = 1;
    #exit $ERRORS{$status};

  } elsif ( $perfdata >= $warning && $perfdata < $critical ) {
    $status[$i] = "WARNING";
    $flag_w = 1;
    #exit $ERRORS{$status};

  } elsif ($perfdata >= $critical) {
    $status[$i] = "CRITICAL";
    $flag_c = 1;
    #exit $ERRORS{$status};

  }

  $output .= "- $k[$i]: $kpi[$i] ".$unit." ";
  $perf .= $k[$i]."=".$perfdata.$unit.";".$warning.";".$critical.";".$min.";".$max." ";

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
#  foreach $i (@key) {
  for($i=1;$i<@kpi;$i++) {
    print ("$k[$i] = $kpi[$i] - Statut: $status[$i]\n");
  }
}

