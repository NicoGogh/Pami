#!/usr/bin/perl -w
use strict;
use warnings;
use Getopt::Long;
use Data::Dumper;
use Cwd 'abs_path';
use Time::Local 'timelocal';
use DBI;
use Time::HiRes qw(gettimeofday);
use POSIX qw( strftime );
use constant  {
    UNKNOWN  => 3,
    INFO => "INFO",
    ERROR => "ERROR",
    WARN => "WARNING",
    DEBUG => "DEBUG",
    PROGNAME => $0
};
my $programFolder = abs_path($0);
$programFolder =~ s/\/bin\/[\w0-9\-\.]+$//i;

my $configFile = $programFolder."/etc/config.pm";
if (!-r $configFile) {
    exitProgram(UNKNOWN, "Cannot read ".$configFile);
}
require $configFile;
use vars qw($centreonDb $bufferDb $externalCmdPipe);

sub exitProgram {
    my ($code, $message) = @_;
    print $message."\n";
    exit $code;
}

sub handleDbError {
    writeLog(ERROR, shift);
}

my $options = {};
my $getOptError = GetOptions ($options,
    "help",
    "verbose",
    "log-dir=s"
);

if (defined($options->{help})) {
    print_help();
}

if (!$getOptError) {
    exitProgram(UNKNOWN, "Unknown option(s) or invalid values are specified. Check option --help");
}
sub print_help {
    my $message = "Available plugin options:\n".
        "--log-dir (mandatory) Répertoire de stockage des fichiers de logs.\n".
        "--verbose (optionnal) DEBUG mode. Prints SQL queries.\n";
    print $message;
    exit UNKNOWN;
}
if (!defined($options->{'log-dir'})) {
    exitProgram(UNKNOWN, "Missing mandatory option --log-dir");
}
$options->{'log-dir'} =~ s/[\/]+$//;
if (!-w $options->{'log-dir'}) {
    exitProgram(UNKNOWN, "Le répertoire de logs ".$options->{'log-dir'}." doit être modifiable.");
}
writeLog(INFO, "Starting Program.");
my $bufferDb = connectDB($bufferDb, $bufferDb->{"db"});
queryDB($bufferDb, "SET character_set_connection=utf8");
queryDB($bufferDb, "SET NAMES utf8");
# purge of old alarms
my $purgeQuery = "DELETE FROM clears WHERE clear_timestamp < ".(time() - 3600);
writeLog(DEBUG, "Purge of alarms older than 1 hour [SQL query: ".$purgeQuery."]");
queryDB($bufferDb, $purgeQuery);
# get all uncleard alarms
my $uncleardAlarmsQuery = "SELECT * FROM clears WHERE alarm_found_timestamp is NULL";
my $sth1 = queryDB($bufferDb, $uncleardAlarmsQuery);
my $countUncleared = 0;
my $countCleared = 0;
while(my $clear = $sth1->fetchrow_hashref()) {
    $countUncleared++;
    my $query = "SELECT h.name as host_name, s.description, s.output, s.last_state_change".
        " FROM hosts h, services s".
        " WHERE s.output LIKE '[".uc($clear->{alarm_type})."]% ID:".$clear->{alarm_id}." %'".
            "AND s.host_id = h.host_id";
    writeLog(DEBUG, "Search alarm to clear in Centreon DB [SQL query: ".$query."]");
    my $centstorage = connectDB($centreonDb, $centreonDb->{"centstorage_db"});
    my $sth2 = queryDB($centstorage, $query);
    my $count = 0;
    if(my $row = $sth2->fetchrow_hashref()) {
        writeLog(INFO, "Found alarm with [host: ".$row->{host_name}."] [service: ".$row->{description}."] [output: ".$row->{output}."]");
        my $updateQuery = "UPDATE clears SET alarm_found_timestamp = ".time().
        ", last_state_change='".$row->{'last_state_change'}."',".
        " service_output='".$row->{output}."',".
        " host_name='".$row->{host_name}."', service_description='".$row->{description}."'".
        " WHERE alarm_id = ".$clear->{alarm_id};
        queryDB($bufferDb, $updateQuery);
        my $serviceOutput = $row->{output};
        $serviceOutput =~  s/ALARME/CLEAR/;
        $serviceOutput =~  s/\[SDH\]//i;
        $serviceOutput =~  s/\[HC4\]//i;
        $row->{output} = "[".uc($clear->{alarm_type})."] ".$serviceOutput;
        my $dt = strftime("%Y-%m-%d %H:%M:%S", localtime($clear->{clear_timestamp}));
        $row->{output} =~ s/[0-9]{4}\-[0-9]{2}\-[0-9]{2}T[^s]+/$dt/;
        my $cmd = "[".$clear->{clear_timestamp}.
            "] PROCESS_SERVICE_CHECK_RESULT;".$row->{host_name}.
            ";".$row->{description}.";0;".$row->{output};
        chomp($cmd);
        `/usr/bin/printf \"$cmd\n\" >> $externalCmdPipe`;
        writeLog(DEBUG, "External command sent for alarm #".($count + 1)." [cmd: /usr/bin/printf \"".$cmd."\\n\" >> ".$externalCmdPipe."]");
        $countCleared++;
    }
    
}
writeLog(INFO, "[Uncleared alarms:".$countUncleared."] [Cleared alarms:".$countCleared."]");
writeLog(INFO, "Program finished.");
sub writeLog {
    my ($sev, $msg) = @_;
    if (!defined($sev) || !defined($msg) || ($sev eq DEBUG && !$options->{'verbose'})) {
        return;
    } 
    my ($sec, $min, $hour, $mday, $mon, $year, $wday, $yday, $isdst) = localtime();
    my $date = (1900 + $year)."-".($mon + 1 < 10 ? "0".($mon + 1) : $mon + 1)."-".($mday + 1 < 10 ? "0".($mday + 1) : $mday + 1);
    if (open (FH, '>>', $options->{'log-dir'}."/sdh-hc4-cron.".$date.".log")) {
        print FH "[".localtime(Time::HiRes::gettimeofday)."] [".$sev."] ".(defined($options->{type}) ? "[".$options->{type}."] " : "").$msg."\n";
        close(FH);
    }
    if ($sev eq ERROR) {
        exit UNKNOWN;
    }
}

# Database connection
sub connectDB {
    my $config = shift;
    my $db = shift;
    if (!defined($config) || !defined($config->{"type"}) || !defined($config->{"host"})
        || !defined($db) || !defined($config->{"user"}) || !defined($config->{"password"})) {
        writeLog(ERROR, "Missing database connection parameters in config file");
    }
    my $connect_str = "DBI:".$config->{"type"}.":"."database=".$db.";host=".$config->{"host"};
    $connect_str .= (defined($config->{'socket'}) ? ";mysql_socket=".$config->{'socket'} : "");
    $config->{"password"} = ($config->{"password"} eq "" ? undef : $config->{"password"} );
    writeLog(DEBUG, "Connecting database ".$connect_str." with user ".$config->{"user"});
    my $instance= DBI->connect(
        $connect_str,
        $config->{"user"},
        $config->{"password"},
        { "RaiseError" => 1, "PrintError" => 1, "AutoCommit" => 1, HandleError => \&handleDbError }
    );
    
    if (!defined($instance)) {
        writeLog(ERROR, "Cannot connect to database ".$db);
    }
    return $instance;
}

# Database query
sub queryDB {
    my ($instance, $query) = @_;
    my $statement = $instance->prepare($query);
    if (defined($instance->errstr)) {
        writeLog(ERROR, "Cannot connect to database ".$instance->errstr);
    }
    $statement->execute;
    if (defined($instance->errstr)) {
        writeLog(ERROR, "MySQL error : ".$instance->errstr);
    }
    return $statement;
}


