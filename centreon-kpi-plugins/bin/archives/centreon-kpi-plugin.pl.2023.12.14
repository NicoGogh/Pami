#!/usr/bin/perl -w
use strict;
use warnings;
use Getopt::Long;
use Data::Dumper;
use Cwd 'abs_path';
use DBI;
my $pid= getpgrp(0);

my $programFolder = abs_path($0);
$programFolder =~ s/\/bin\/[a-z\-\.]+$//;

require $programFolder."/etc/db_config.pm";
my $configFile = "service_types.conf";
my $configFullPath = $programFolder."/etc/".$configFile;
use vars qw($dbConfig);

use constant  {
    OK   => 0,
    WARNING   => 1,
    CRITICAL  => 2,
    UNKNOWN  => 3,
    PROGNAME => $0
};
sub exitProgram {
    my ($code, $message) = @_;
    print $message."\n";
    exit $code;
}
if (! -r $configFullPath) {
    exitProgram(UNKNOWN, "Cannot find configuration file ".$configFullPath);   
}
# getting metric agregation types
open(FH, '<', $configFullPath);
my $metricConfig = {};
my $metricOrderConfig = {};
my $metrics = {};
my $metricOrders = [];
my $line = 1;
while (<FH>) {
    chomp($_);
    if ($_ eq "") {
        next;
    } elsif ($_ =~ /^\s*([\w\_\-]+)\s*\=\s*(.+)\s*$/i) {
        my $ruleName= lc($1);
        my @tab = split(/\;/, $2);
        if (!defined($ruleName) || !scalar(@tab)) {
            exitProgram(UNKNOWN, "Syntax error line ".$line." in configuration file ".$configFullPath);
        }
        my %rules = ();
        my $i = 0;
        my @ruleOrders = ();
        foreach(@tab) {
            if ($_ =~ /\s*(.+)\s*\:\s*(.+)\s*$/) {
                $rules{lc($1)} = $2;
                push(@ruleOrders, $1);
            } else {
                exitProgram(UNKNOWN, "Syntax error line ".$line." in configuration file ".$configFullPath);
            }
            $i++;
        }
        $metricConfig->{$ruleName} = \%rules;;
        $metricOrderConfig->{$ruleName} = \@ruleOrders
    } else {
        exitProgram(UNKNOWN, "Syntax error line ".$line." in configuration file ".$configFullPath);
    }
    $line++;
}
if (!scalar(keys(%$metricConfig))) {
    exitProgram(UNKNOWN, "Error with configuration file ".$configFullPath.". Empty file or syntax error\n");
}

sub handleDbError {
    exitProgram(UNKNOWN, shift);
}
# Database connection
sub connectDB {
    if (!defined($dbConfig) || !defined($dbConfig->{"type"}) || !defined($dbConfig->{"host"})
        || !defined($dbConfig->{"db"}) || !defined($dbConfig->{"user"}) || !defined($dbConfig->{"password"})) {
        exitProgram(UNKNOWN,  "Missing database connection parameters in config file");
    }
	my $connect_str = "DBI:".$dbConfig->{"type"}.":"."database=".$dbConfig->{"db"}.";host=".$dbConfig->{"host"};
    $connect_str .= (defined($dbConfig->{'socket'}) ? ";mysql_socket=".$dbConfig->{'socket'} : "");
    $dbConfig->{"password"} = ($dbConfig->{"password"} eq "" ? undef : $dbConfig->{"password"} );

	my $instance= DBI->connect(
        $connect_str,
        $dbConfig->{"user"},
        $dbConfig->{"password"},
		{ "RaiseError" => 1, "PrintError" => 1, "AutoCommit" => 1, HandleError => \&handleDbError }
    );
    
    if (!defined($instance)) {
        exitProgram(UNKNOWN, "Cannot connect to database ".$dbConfig->{"db"});
    }
    return $instance;
}

# Database query
sub queryDB {
	my ($instance, $query) = @_;
	my $statement = $instance->prepare($query);
	if (defined($instance->errstr)) {
        exitProgram(UNKNOWN, "Cannot connect to database ".$instance->errstr);
	}
    $statement->execute;
    if (defined($instance->errstr)) {
        exitProgram(UNKNOWN, "MySQL error : ".$instance->errstr);
	}
    return $statement;
}

my $options = {};
my $getOptError = GetOptions ($options,
    "help",
    "sum=s",
    "sub:s",
    "sum-regex=s",
    "sum-regex-exclude:s",
    "sub-regex:s",
    "sub-regex-exclude:s",
    "service-type=s",
    "check-interval=i",
    "missing-metric-state=s",
    "max-value:f",
    "metric-unit:s",
    "--verbose"
);

if (defined($options->{'help'})) {
    print_help();
}
if (!$getOptError) {
    exitProgram(UNKNOWN, "Unknown option(s) or invalid values are specified. Check option --help");
}
sub print_help {
    my $message = "Available plugin options:\n".
        "--check-interval         (mandatory) plugin check interval in minutes. The value must be an integer\n".
        "--service-type           Type of service to aggregate. Configuration set in file ".$configFile."\n".
        "                         Available values : ".join("|", sort(keys(%$metricConfig)))."\n".
        "--sum                    Mandatory if option --sum-regex not specified\n".
        "                         List of specific services to sum.\n".
        "                         Example: --sum='host1,traffic-eth0|host2,traffic-eth1'\n".
        "--sum-regex              Mandatory if option --sum-regex not specified)\n".
        "                         Match services to sum using regexp.\n".
        "                         Example: --sum-regex='LCE-*,,Traffic-Eth*||MCE-*,,Traffic-gi0/*'\n".
        "--sub                    (optionnal) works only with option --sum\n".
        "                         Sub aggregates from --sum results\n".
        "                         Example: --sub='host1,traffic-Gi0/1|host2,traffic-Gi0/1'\n".
        "--sub-regex              (optionnal) works only with option --sub-regex\n".
        "                         Sub aggregates from --sum-regex results\n".
        "                         Example: --sub-regex='LCE-*,,Traffic-Eth1*||MCE-*,,Traffic-gi0/1*'\n".
        "--sum-regex-exclude      (optionnal) works only with option --sum-regex.\n".
        "                         Exclude some services matched with option --sum-regex (use the same syntax)\n".
        "--sub-regex-exclude      (optionnal) works only with option --sub-regex.\n".
        "                         Exclude some services matched with option --sub-regex (use the same syntax)\n".
        "--missing-metric-state  (optionnal) works only for options --sum and --sub\n".
        "                         Set plugin status if some specified host, service or metric are missing\n".
        "                         Available values : OK|WARNING|CRITICAL|UNKNOWN\n".
        "                         Perfdata are calculated only for OK state\n".
        "--max-value              Perfdata max value (bandwidth registered for a network interface for example)\n".
        "                         This value will not change the service state (or plugin return code)\n".
        "--verbose                (optionnal) DEBUG mode. Prints SQL queries.\n";
    print $message;
    exit UNKNOWN;
}
# check options
if ((!defined($options->{'sum'}) && !defined($options->{'sum-regex'}))
    || !defined($options->{'service-type'}) || !defined($options->{'check-interval'})) {
    my $message = "Missing mandatory parameters. Check --help. Plugin execution example: \n".
    PROGNAME." --check-interval=5 --service-type=TRAFFIC_SNMP --sum='host1,traffic-eth0|host2,traffic-eth1'\n".
    PROGNAME." --check-interval=15  --service-type=ISAM_KPI --sum-regex='LCE-*,,Traffic-Eth*||MCE-*,,Traffic-gi0/*'";
    exitProgram(UNKNOWN, $message);
}
$options->{'service-type'} = lc($options->{'service-type'});
if (!defined($metricConfig->{$options->{'service-type'}})) {
    exitProgram(UNKNOWN, "Available values for option --service-type : ".join(",", sort(keys(%$metricConfig))));
} else {
    $metrics = $metricConfig->{$options->{'service-type'}};
    $metricOrders = $metricOrderConfig->{$options->{'service-type'}};
}

if (defined($options->{'sum'}) && defined($options->{'sum-regex'})) {
    exitProgram(UNKNOWN, "Use option --sum OR option --sum-regex");
}
if (defined($options->{'missing-metric-state'}) && !defined($options->{'sum'})) {
    exitProgram(UNKNOWN, "Option --missing-metric-state works only with option --sum");
}
if (defined($options->{'sub'}) && !defined($options->{'sum'})) {
    exitProgram(UNKNOWN, "Option --sub works only with option --sum");
}
if (defined($options->{'sum-regex-exclude'}) && !defined($options->{'sum-regex'})) {
    exitProgram(UNKNOWN, "Option --sum-regex-exclude works only with option --sum-regex");
}
if (defined($options->{'sub-regex-exclude'}) && !defined($options->{'sub-regex'})) {
    exitProgram(UNKNOWN, "Option --sub-regex-exclude works only with option --sub-regex");
}
elsif (defined($options->{'missing-metric-state'}) && $options->{'missing-metric-state'} !~ /^OK|WARNING|CRITICAL|UNKNOWN$/i) {
    exitProgram(UNKNOWN, "Wrong parameter for option --missing-metric-state. Available values : OK, WARNING, CRITICAL, UNKNOWN");
} elsif (!defined($options->{'missing-metric-state'})) {
    $options->{'missing-metric-state'} = UNKNOWN;
} else {
    my %mss = ('OK' => OK, 'WARNING' => WARNING, 'CRITICAL' => CRITICAL, 'UNKNOWN' => UNKNOWN);
    $options->{'missing-metric-state'} = $mss{uc($options->{'missing-metric-state'})};
}

if (defined($options->{'max-value'})) {
    $options->{'max-value'} =~ s/\,/\./;
}
if (defined($options->{'metric-unit'}) && $options->{'metric-unit'} eq "") {
    $options->{'metric-unit'} = undef;
}

my @notMandatoryOptions = ('sub', 'sub-regex', 'sum-regex-exclude', 'sub-regex-exclude');
foreach(@notMandatoryOptions) {
    if (defined($options->{$_}) && $options->{$_} eq "") {
        $options->{$_} = undef;
    }
}

my $db = connectDB();
queryDB($db, "SET character_set_connection=utf8");
queryDB($db, "SET NAMES utf8");

my $aggs = (
    defined($options->{'sum'}) ? runSpecificServices($options->{'sum'}, $options->{'sub'})
    : runRegex($options->{'sum-regex'}, $options->{'sub-regex'}, $options->{'sum-regex-exclude'}, $options->{'sub-regex-exclude'})
);

my $msg = "";
my $perfdata =  "";
my $status = OK;
#foreach(sort(keys(%$aggs))) {
my $errorMsg = "";
foreach(@$metricOrders) {
    if (defined($metrics->{$_}) && defined($aggs->{$_})) {
        $msg .= $metrics->{$_}.": ".(defined($options->{'metric-unit'}) ? getFormatedMetricValue($aggs->{$_}).$options->{'metric-unit'} : $aggs->{$_}).", ";
        $perfdata .= $_."=".$aggs->{$_}.(defined($options->{'metric-unit'}) ? $options->{'metric-unit'} : '').(defined($options->{'max-value'}) ? ";;;".$options->{'max-value'}."; " : ";;;; ");
    } else {
        $errorMsg .= $_.", ";
    }
}
chop($errorMsg);
$msg =~  s/\, $//;
if (defined($options->{'max-value'}) && $options->{'max-value'} =~ /[0-9]+/ && $options->{'max-value'}) {
    $msg .= " Limit: ".getFormatedMetricValue($options->{'max-value'}).(defined($options->{'metric-unit'}) ? $options->{'metric-unit'} : '');
    $perfdata .= "limit=".$options->{'max-value'}.(defined($options->{'metric-unit'}) ? $options->{'metric-unit'} : '');
} else {
    chop($perfdata);
}
if ($msg eq '') {
    exitProgram(UNKNOWN, "No result found");
}
exitProgram(OK, $msg.($errorMsg ne "" ? " (Metrics not found: ".$errorMsg.")" : "")."|".$perfdata);

sub getPerfData {
    my $includeServicesClauses = shift;
    my $excludeServices = undef;
    if (scalar(@_)) {
        $excludeServices = shift;
    }
    if (!defined($includeServicesClauses) || $includeServicesClauses eq '') {
        exitProgram(UNKNOWN, "Services to query not defined.");
    }
    my $query = "SELECT LOWER(h.name) as host, LOWER(s.description) as service, s.last_check, LOWER(m.metric_name) as metric, m.unit_name as unit, m.current_value".
        " FROM hosts h, services s, index_data i, metrics m".
        " WHERE  h.host_id = s.host_id AND s.enabled = 1 AND s.perfdata IS NOT NULL AND s.perfdata <> ''".
        " AND i.host_id = h.host_id AND i.service_id = s.service_id AND m.index_id = i.id".
        " AND s.last_check >= UNIX_TIMESTAMP(DATE_SUB(NOW(), INTERVAL ".$options->{'check-interval'}." MINUTE))".
        " AND m.metric_name in ('".join("', '", keys(%$metrics))."')".
        " AND (".$includeServicesClauses.") ".
        (defined($excludeServices) ? " AND (".$excludeServices.")" : "");
    return queryDB($db, $query);
}

sub getTotals {
    my $sth = shift;
    my $aggType = shift;
    my $services = {};
    if (scalar(@_)) {
        $services = shift;
    }
    my %totals = ();
    while (my $row = $sth->fetchrow_hashref) {
        if (!defined($services->{$row->{'host'}."|".$row->{'service'}."|".$row->{'metric'}})) {
            $services->{$row->{'host'}."|".$row->{'service'}."|".$row->{'metric'}} = 1;
            $totals{$row->{'metric'}} = (defined($totals{$row->{'metric'}}) ?
                $totals{$row->{'metric'}} + $row->{'current_value'} : $row->{'current_value'});
        }
    }
    if ($options->{'missing-metric-state'} != OK) {
        my @missingServices = ();
        foreach(sort(keys(%$services))) {
            if (!$services->{$_}) {
                $_ =~ s/\|/\,/;
                push @missingServices, $_;
            }
        }
        if (scalar(@missingServices)) {
            my $missingServiceStr = join("; ", @missingServices);
            $missingServiceStr =~  s/\|/,/g;
            exitProgram($options->{'missing-metric-state'}, $aggType." : Cannot find the following metric(s) (host,service,metric) : ".$missingServiceStr);
        }
    }
    my @missingMetrics = ();
    foreach (sort(keys(%$metrics))) {
        if (!defined($totals{$_})) {
            $_ =~ s/\|/\,/;
            push @missingMetrics, $_;
        }
    }
    if (scalar(@missingMetrics)) {
        my $missingMetricStr = join("; ", @missingMetrics);
        $missingMetricStr =~  s/\|/\,/g;
        exitProgram(UNKNOWN, $aggType." : Cannot calculate values for the following metrics : ".$missingMetricStr);
    }
    return \%totals;
}

sub getSpecificServiceList {
    my ($optionValue, $optionType) = @_;
    my @hosts = split(/\|/, $optionValue);
    if (!scalar(@hosts)) {
        exitProgram(UNKNOWN, $optionType." : empty value. No service to aggregate");
    };
    my @sumClauses = ();
    my %services = ();
    foreach (@hosts) {
        my @svc = split(/\,/, $_);
        if (scalar(@svc) != 2 || $svc[0] eq "" || $svc[1] eq "") {
            exitProgram(UNKNOWN, $optionType." : Syntax error");
        }
        push @sumClauses, "(host_name = '".$svc[0]."' and service_description = '".$svc[1]."')";
        foreach(keys(%$metrics)) {
            $services{lc($svc[0])."|".lc($svc[1])."|".$_} = undef;
        }
    }
    return (\%services, join(' OR ', @sumClauses));
}

sub runSpecificServices {
    my ($sum, $sub) = @_;
    my ($services, $whereClauses) = getSpecificServiceList($sum, '--sum');
    my $totals = getTotals(getPerfData($whereClauses), '--sum', $services);
    if (defined($options->{'sub'})) {
        ($services, $whereClauses) = getSpecificServiceList($sub, '--sub');
        my $totalToSub = getTotals(getPerfData($whereClauses), '--sub', $services);
        foreach(keys(%$totals)) {
            if (defined($totalToSub->{$_})) {
                $totals->{$_} -= $totalToSub->{$_} + 0;
            }
        }
    }
    return $totals;
}

sub runRegex {
    my ($sum, $sub, $sumExclude, $subExclude) = @_;
    my $sqlSumServices = getRegexServiceList($sum, '--sum-regex', 'REGEXP');
    my $sqlExcludeServices = (defined($sumExclude) ? getRegexServiceList($sumExclude, '--sum-regex-exclude', 'NOT REGEXP') : undef);
    my $totals = getTotals(getPerfData($sqlSumServices, $sqlExcludeServices), '--sum-regex');
    if (defined($options->{'sub-regex'})) {
        $sqlSumServices = getRegexServiceList($sub, '--sub-regex', 'REGEXP');
        $sqlExcludeServices = (defined($subExclude) ? getRegexServiceList($subExclude, '--sub-regex-exclude', 'NOT REGEXP') : undef);
        my $totalToSub = getTotals(getPerfData($sqlSumServices, $sqlExcludeServices), '--sub-regex');
        foreach(keys(%$totals)) {
            if (defined($totalToSub->{$_})) {
                $totals->{$_} -= $totalToSub->{$_} + 0;
            }
        }
    }
    return $totals;
}

sub getRegexServiceList {
    my ($optionValue, $optionType, $regexFunc) = @_;
    my @hosts = split(/\|\|/, $optionValue);
    if (!scalar(@hosts)) {
        exitProgram(UNKNOWN, $optionType." : empty value. No service to aggregate");
    };
    my @clauses = ();
    foreach (@hosts) {
        my @svc = split(/\,\,/, $_);
        if (scalar(@svc) != 2 || $svc[0] eq "" || $svc[1] eq "") {
            exitProgram(UNKNOWN, $optionType." : Syntax error");
        }
        push @clauses, "(CONCAT(host_name, ';', service_description)  ".$regexFunc." '".$svc[0].";".$svc[01]."')";
    }
    if (!scalar(@clauses)) {
        exitProgram(UNKNOWN, $optionType." : syntax error. No service to aggregate");
    }
    if ($regexFunc eq 'REGEXP') {
        return (scalar(@clauses) == 1 ? join(' OR ', @clauses) : "(".join(' OR ', @clauses).")");
    }
    return join(' AND ', @clauses);
}

sub getFormatedMetricValue {
    my $metricVal = shift;
    my %scales = (
        1000000000 => 'G',
        1000000 => 'M',
        1000 => 'K'
    );
    for (my $i = 1000000000; $i >= 1000;) {
        if ($metricVal / $i > 1) {
            $metricVal = sprintf ("%.2f", $metricVal/$i)." ".$scales{$i};
            last;
        }
        $i /=1000;
    }
    return $metricVal;
}
