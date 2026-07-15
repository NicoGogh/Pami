#!/usr/bin/perl -w
use strict;
use DBI;
use Getopt::Long;
use Cwd 'abs_path';
use Data::Dumper;
use Search::Elasticsearch;

use IO::Socket::SSL;

$ENV{'no_proxy'} = '*';

my $path = abs_path($0);
$path =~ s/bin\/.*.pl//;

# Getting node info from lib conf.pm
use vars qw($sgbd $indexes);

my $esConf = $sgbd->{'esNodes'};

# Getting command line options
my $options;
Getopt::Long::Configure('bundling');
$options->{'returnCode'} = GetOptions ("h|help" => \$options->{"help"},
                         "interval-type=s" => \$options->{"interval-type"},
                         "index=s" => \$options->{"index"},
                                           "field=s" => \$options->{'field'},
                         "es-url=s" => \$options->{'url'},
                         "max-delay=i" => \$options->{'delay'},
                         "credentials=s" => \$options->{'credentials'}
                        );
if (!$options->{'returnCode'}) {
  exit 3;
}

if (defined($options->{"help"})) {
     help();

}
sub help {
  print "Usage: $0\n";
  print "      [-h||--help] \n";
  print "      [--index] Label of a specific index to process\n";
  print "      [--interval-type] hour/day\n";
  exit 3;
}
if (!defined($options->{'interval-type'})) {
        print "Error: Missing option --interval-type\n";
        exit 3;
}
if ($options->{'interval-type'} ne "hourly" && $options->{'interval-type'} ne "daily") {
        print "Error: Possible values for option --interval-type : hourly or daily\n";
        exit 3;
}
if (!defined($options->{'delay'})) {
        print "Error: missing option --max-delay\n";
        exit 3;
}
if (!defined($options->{'field'})) {
        print "Error: Missing option --field\n";
        exit 3;
}
if (!defined($options->{'index'})) {
        print "Error: Missing option --index\n";
        exit 3;
}
if (!defined($options->{'url'})) {
        print "Error: Missing option --es-url\n";
        exit 3;
}


my $instance = undef;

if (defined($options->{'credentials'}) && $options->{'credentials'} ne "") {
        $instance = Search::Elasticsearch->new(
                                #trace_to => 'Stdout',
                                #log_to => 'Stdout',
                                client => '7_0::Direct',
                                cxn => 'NetCurl',
                        nodes => [$options->{'url'}],
                userinfo => $options->{'credentials'},
                ssl_opts => {
      SSL_verify_mode => IO::Socket::SSL::SSL_VERIFY_NONE
    }
        );
} else {
        $instance = Search::Elasticsearch->new(
                        #deprecate_to => 'Stdout',
                        cxn => 'NetCurl',
                        nodes => [$options->{'url'}]
        );
}

if (!$instance->indices->exists(index => $options->{'index'})) {
  print "Index ".$options->{'index'}." does not exists\n";
  exit 3;
}
my $search = { 'aggregations' => {
  'max_datetime' => {
    'max' => {
      'field' => $options->{'field'}
      }
    }
  }
};
my $searchResult = $instance->search( index => $options->{'index'}, body => $search);
if (!defined($searchResult->{'aggregations'}) ||
         !defined($searchResult->{'aggregations'}->{'max_datetime'}) ||
         !defined($searchResult->{'aggregations'}->{'max_datetime'}->{'value'})) {
        print "Error Could not fetch result\n";
        exit 3;
}

my $maxDateTime = $searchResult->{'aggregations'}->{'max_datetime'}->{'value'}/1000;
my $refTime = time();
my ($sec,$min,$hour,$mday,$mon,$year,$wday,$yday,$isdst) = localtime($refTime);
if ($options->{'interval-type'} eq "hourly") {
        $refTime -= $sec + $min * 60 + ($options->{'delay'} * 3600);
} else {
        $refTime -= $sec + $min * 60 + $hour * 3600 + ($options->{'delay'} * 86400);
}
($sec,$min,$hour,$mday,$mon,$year,$wday,$yday,$isdst) = localtime($maxDateTime);
$year += 1900;
$mon++;
if ($mon < 10) {
        $mon = "0".$mon;
}
if ($mday < 10) {
        $mday = "0".$mday;
}
if ($hour < 10) {
        $hour = "0".$hour;
}
if ($min < 10) {
        $min = "0".$min;
}

print "Data freshness : ".$year."-".$mon."-".$mday." ".$hour.":".$min."\n";

if ($refTime > $maxDateTime) {
        exit 2;
}
exit 0;
