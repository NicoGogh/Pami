#!/usr/bin/perl -w
use strict;
use warnings;
use Getopt::Long;
use Data::Dumper;
use Cwd 'abs_path';
use Time::Local 'timelocal';
use DBI;
use Time::HiRes qw(gettimeofday);
use constant  {
    OK   => 0,
    WARNING   => 1,
    CRITICAL  => 2,
    UNKNOWN  => 3,
    INFO => "INFO",
    ERROR => "ERROR",
    WARN => "WARNING",
    DEBUG => "DEBUG",
    PROGNAME => $0
};

my $programFolder = abs_path($0);
$programFolder =~ s/\/bin\/[\w0-9\-\.]+$//i;
my $serviceConfFile = $programFolder."/etc/alarms.pm";
my $configFile = $programFolder."/etc/config.pm";
if (!-r $serviceConfFile) {
    exitProgram(UNKNOWN, "Cannot read ".$serviceConfFile);
    writeLog(ERROR, "Cannot read alarms.pm");
}
if (!-r $configFile) {
    exitProgram(UNKNOWN, "Cannot read ".$configFile);
    writeLog(ERROR, "Cannot read config.pm");
}
require $configFile;
require $serviceConfFile;
use vars qw($centreonDb $services $externalCmdPipe $bufferDb);

# Ajouter la variable pour récupérer le PID de l'exécutable
my $pid = $$;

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
    "type=s",
    "state=i",
    "clear",
    "output=s",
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
        "--type    (mandatory) Alarm type (sdh|hc4).\n".
        "--state   (mandatory) service state id (value between 0 and 3): command macro \$SERVICESTATEID\$.\n".
        "--output  (mandatory) service output: command macro \$SERVICEOUTPUT\$.\n".
        "--log-dir (mandatory) Répertoire de stockage des fichiers de logs.\n".
        "--clear   (optionnal) clears all services which have the ID defined in option --output.\n".
        "--verbose (optionnal) DEBUG mode. Prints SQL queries.\n";
    print $message;
    exit UNKNOWN;
}
if (!defined($options->{type}) || !defined($options->{state}) || !defined($options->{output}) || !defined($options->{'log-dir'})) {
    exitProgram(UNKNOWN, "Missing mandatory options");
}
$options->{'log-dir'} =~ s/[\/]+$//;
if (!-w $options->{'log-dir'}) {
    exitProgram(UNKNOWN, "Le répertoire de logs ".$options->{'log-dir'}." doit être modifiable.");
}
$options->{type} = lc($options->{type});
if ($options->{state} < 0 || $options->{state} > 3) {
    writeLog(ERROR, "Option --state must be a value between 0 and 3. Or use command macro \$SERVICESTATEID\$");
}
if (!defined($services->{$options->{type}})) {
    writeLog(ERROR, "Unknown alarm type ".$options->{type}.". Check your configuration file ".$serviceConfFile);
}

if (!defined($externalCmdPipe) || !-w $externalCmdPipe) {
    writeLog(ERROR, "Centreon Engine external command pipe is not writable");
}
if (!defined($services)) {
    writeLog(ERROR, "No service configuration defined in file ".$serviceConfFile);
}
writeLog(INFO, "Starting message processing [state: ".$options->{state}."] [output: ".$options->{output}."]");
my $centreon = connectDB($centreonDb, $centreonDb->{"centreon_db"});

queryDB($centreon, "SET character_set_connection=utf8");
queryDB($centreon, "SET NAMES utf8");

my $event = undef;
if ($options->{output} =~ /^CLEAR/ || defined($options->{clear})) {
    writeLog(DEBUG, "Processing event as a CLEAR event after 2 seconds sleep.");
    sleep(2);
    clearAlarm();
} else {
    if ($options->{type} eq "sdh") {
        writeLog(DEBUG, "Parsing SDH alarm [output: ".$options->{output}."]");
        $event = parseSDHEvent();
    } else {
        writeLog(DEBUG, "Parsing HC4 alarm [output: ".$options->{output}."]");
        $event = parseHC4Event();
    }
    if (!defined($event)) {
        writeLog(ERROR, "Cannot parse event [output:".$options->{output}."]");
    }
    writeLog("DEBUG", "Alarm parsed from output : ". join(' ', map { "[$_: $event->{$_}]" } keys %$event));
    submitResultToCentreon(matchAlarmWithService($event));
}

sub clearAlarm {
    my ($id, $dateTime, $timestamp) = (undef, undef, undef);
    my $outputTime = undef;
    if (lc($options->{type}) eq 'sdh') {
        writeLog(DEBUG, "Looking for alarm ID (output must match /ID:([0-9]+)/) and timestamp (output must match /\\s+([0-9]+)\\s+ID\\:/)");
    } else {
        writeLog(DEBUG, "Looking for alarm ID (output must match /ID:\\s*([0-9]+)/) and timestamp (output must match /([0-9]{4}\\-[0-9]{2}\\-[0-9]{2}T[^s]+)/)");
    }
    if ($options->{output} =~ /ID:([0-9]+)/ && lc($options->{type}) eq 'sdh') {
        $id = $1;
        if ($options->{output} =~ /\s+([0-9]+)\s+ID\:/) {
            $outputTime = $1;
        }
        ($dateTime, $timestamp) = getSDHDate($outputTime);
    } elsif ($options->{output} =~ /ID:\s*([0-9]+)/ && lc($options->{type}) eq 'hc4') {
        $id = $1;
        if ($options->{output} =~ /([0-9]{4}\-[0-9]{2}\-[0-9]{2}T[^s]+)/) {
            $outputTime = $1;
        }
        ($dateTime, $timestamp) = getHC4Date($outputTime);
    } else {
        writeLog(DEBUG, "Bad output format, cannot determine event ID to clear [output: ".$options->{output}."]");
        exitProgram(OK, "Bad output format, cannot determine event ID to clear (".$options->{output}.")");
    }
    writeLog(DEBUG, "Clearing alarm [ID: ".$id."] [dateTime: ".$dateTime."] [Timestamp: ".$timestamp."] [output: ".$options->{output}."]");
    my $centstorage = connectDB($centreonDb, $centreonDb->{"centstorage_db"});
    my $query = "SELECT h.name as host_name, s.description, s.output".
        " FROM hosts h, services s".
        " WHERE s.output LIKE '[".uc($options->{type})."]% ID:".$id." %'".
            "AND s.host_id = h.host_id";
    writeLog(DEBUG, "Search alarm to clear in Centreon DB [SQL query: ".$query."]");
    my $queryTimestamp = time();
    my $sth = queryDB($centstorage, $query);
    my $count = 0;
    while(my $row = $sth->fetchrow_hashref()) {
        my $serviceOutput = $row->{output};
        writeLog(DEBUG, "Found running alarm in Centreon #".($count + 1)." with [host: ".$row->{host_name}."] [service: ".$row->{description}."] [Centreon output: ".$serviceOutput."]");
        if (defined($options->{clear})) {
            writeLog(DEBUG, "Replacing term in Centreon output : s/ALARME/MANUEL/");
            $serviceOutput =~  s/ALARME/MANUEL/;
        } else {
            writeLog(DEBUG, "Replacing term in Centreon output : s/ALARME/CLEAR/");
            $serviceOutput =~  s/ALARME/CLEAR/;
        }
        $serviceOutput =~  s/\[SDH\]//i;
        $serviceOutput =~  s/\[HC4\]//i;
        $row->{output} = "[".uc($options->{type})."] ".$serviceOutput;
        $row->{output} =~ s/[0-9]{4}\-[0-9]{2}\-[0-9]{2}T[^s]+/$dateTime/;
        writeLog(DEBUG, "Enrich Centreon output with event type (SDH|HC4) and clear dateTime [output: ".$row->{output}."]");
        my $cmd = "[".$timestamp.
            "] PROCESS_SERVICE_CHECK_RESULT;".$row->{host_name}.
            ";".$row->{description}.";".$options->{state}.";".$row->{output};
        chomp($cmd);
        `/usr/bin/printf \"$cmd\n\" >> $externalCmdPipe`;
        writeLog(DEBUG, "External command sent for alarm #".($count + 1)." [cmd: /usr/bin/printf \"".$cmd."\\n\" >> ".$externalCmdPipe."]");
        $count++; 
    }
    if (!$count) {
        writeLog(DEBUG, "No running alarm in Centreon to clear with this CLEAR.");
        writeLog(DEBUG, "Buffering CLEAR in database event for a re-check by sdh-hc4-cron.pl");
        my $buffer = connectDB($bufferDb, $bufferDb->{"db"});
        my $bufferInsertQuery = "INSERT INTO clears (alarm_id, alarm_type, clear_output, clear_timestamp, sql_query_timestamp) VALUES ('".
            $id."','".uc($options->{type})."','".$options->{output}."','".$timestamp."','".$queryTimestamp."')";
        my $sth = queryDB($buffer, $bufferInsertQuery);
        writeLog(DEBUG, "Exiting program, no service to clear for event.");        
        exitProgram(OK, "No service to clear for event ".$options->{output}.")");
    }
    writeLog(DEBUG, "Exiting program.");   
    exitProgram(OK, $options->{output});
}
sub parseHC4Event {
    # "ALARME: SEVERITE: 2 - ID: 1122334455 - 2016-05-23T13:05:00 - CAUSE: 315 - REDRESSEUR - N11110-AFCN-CNEB28-18::MGC306 - AGEO:SUPERVISION"
    writeLog(DEBUG, "Output must match regexp : /^ALARME\: SEVERITE: (.*) - ID: (.*) - (.*) - CAUSE: (.*) - (.*) - (.*) - AGEO:(.{8})/i");  
    if ($options->{output} =~  /^ALARME\: SEVERITE: (.*) - ID: (.*) - (.*) - CAUSE: (.*) - (.*) - (.*) - AGEO:(.{8})/i) {
        writeLog(DEBUG, "Output is matching regex");  
        my @siteRaw = split('/', $4);
        my %event = (
            state => $1, 
            id => $2,
            cause => $4,
            alarm => $5,
            extraInfo => $6,
            site =>$7,
            dateTime => undef,
            timestamp => undef,
            eventType => 'ALARME'
        );
        $event{site} =~ s/\s+$//g;
        ($event{dateTime},$event{timestamp})  = getHC4Date($3);
        return \%event;
    }
    writeLog(ERROR, "Bad output format [output: ".$options->{output}."]");
}
sub getHC4Date {
    my $time = shift;
    if (defined($time) && $time =~ /^([\d]{4})\-([\d]{2})\-([\d]{2})T([\d]{2})\:([\d]{2})\:([\d]{2})$/) {
        return (
            $3."/".$2."/".$1."T".$4.":".$5.":".$6,
            timelocal(int($6),int($5),int($4),int($3), int($2) - 1,int($1))
        );
    }
    my ($sec,$min,$hour,$mday,$mon,$year,$wday,$yday,$isdst) = localtime();
    return (
        $mday."/".($mon + 1)."/".(1900 + $year)."T".
            ($hour < 10 ? "0".$hour : $hour).":".($min < 10 ? "0".$min : $min)
            .":".($sec < 10 ? "0".$sec : $sec),
            timelocal($sec,$min,$hour,$mday, $mon, 1900 + $year)
    );
}
sub parseSDHEvent {
    # ALARME: PORTE warning HouseKeeping La-Roche/ExtInPt#5 20221123151820 ID:49005647

    writeLog(DEBUG, "Output must match regexp : /^ALARME\\:\\s*([^\\s]+)\\s+([^\\s]+)\\s+([^\\s]+)\\s+([^\\s]+)\\s+([\\d]+)\\s+ID\\:([^\\s]+)/i");  
    if ($options->{output} =~  /^ALARME\:\s*([^\s]+)\s+([^\s]+)\s+([^\s]+)\s+([^\s]+)\s+([\d]+)\s+ID\:([^\s]+)/i) {
        writeLog(DEBUG, "Output is matching regex");
        my @siteRaw = split('/', $4);
        my %event = (
            alarm => $1,
            state => $2,
            site => (defined($siteRaw[0]) ? $siteRaw[0] : undef),
            dateTime => undef,
            timestamp => undef, 
            id => $6,
            eventType => 'ALARME'
        );
        ($event{dateTime},$event{timestamp})  = getSDHDate($5);
        return \%event;
    }
    writeLog(ERROR, "Bad output format (".$options->{output}.")");
}
sub getSDHDate {
    my $time = shift;
    if (defined($time) && $time =~ /^([\d]{4})([\d]{2})([\d]{2})([\d]{2})([\d]{2})([\d]{2})$/) {
        return (
            $3."/".$2."/".$1."T".$4.":".$5.":".$6,
            timelocal(int($6),int($5),int($4),int($3), int($2) - 1,int($1))
        );
    }
    my ($sec,$min,$hour,$mday,$mon,$year,$wday,$yday,$isdst) = localtime();
    return (
        $mday."/".($mon + 1)."/".(1900 + $year)."T".
            ($hour < 10 ? "0".$hour : $hour).":".($min < 10 ? "0".$min : $min)
            .":".($sec < 10 ? "0".$sec : $sec),
            timelocal($sec,$min,$hour,$mday, $mon, 1900 + $year)
    );
}
sub matchAlarmWithService {
    my $event = shift;
    my $services = $services->{lc($options->{type})};
    writeLog("DEBUG", "Matching alarm type with Centreon service description");
    foreach (@$services) {
        my $service = $_;
        if (!defined($service->{host}) || !defined($service->{service}) || !defined($service->{alarm})){
            writeLog(WARN, "None of the services defined in ".$serviceConfFile." matches with alarm '".$service->{alarm});
            next;
        }
        if ($service->{alarm} eq $event->{alarm}
            && (!defined($event->{hostPattern}) || $event->{hostPattern} eq $service->{host})) {
            $event->{hostPattern} = $service->{host};
            $event->{service} = $service->{service};
            writeLog("DEBUG", "Found service description and host pattern for alarm [alarm: ".$event->{alarm}."] [service: ".$event->{service}."] [hostPattern: ".$event->{hostPattern}."]");
            return $event;
        }
    }
    if (!defined($event->{service}) || !defined($event->{hostPattern})) {
        writeLog(WARN, "Could not find service description or host pattern for alarm [alarm: ".$event->{alarm}."]");
    }
}

sub submitResultToCentreon {
    my $event = shift;

    my $query = "SELECT host_name ".
        "FROM host h, on_demand_macro_host m ".
        "WHERE h.host_id = m.host_host_id".
            " AND host_name LIKE '".$event->{hostPattern}."%'".
            " AND m.host_macro_name ='\$_HOSTHKSITE\$'".
            " AND m.host_macro_value like '%|".$event->{site}."|%'";
    
    writeLog("DEBUG", "Matching alarm type with Centreon service description [query: ".$query."]");
    my $sth = queryDB($centreon, $query);
    my $count = 0;
    while(my $row = $sth->fetchrow_hashref()) {
        my $output = "[".uc($options->{type})."] ".$event->{eventType}.
            " - ".(defined($event->{state}) && $event->{state} ne "" ? $event->{state} : "none").
            " - ID:".$event->{id}." - ".$event->{dateTime}." - ".$event->{alarm}." - ".$event->{site};
        my $cmd = "[".$event->{timestamp}.
            "] PROCESS_SERVICE_CHECK_RESULT;".(defined($event->{hostSuffix}) ? $row->{host_name}."-".$event->{hostSuffix} : $row->{host_name}).
            ";".$event->{service}.";".$options->{state}.";".$output;
        writeLog("DEBUG", "Sending external command to Centreon [cmd: ".$cmd."]");
        `/usr/bin/printf \"$cmd\n\" >> $externalCmdPipe`;
        $count++;
    }
    if (!$count) {
        writeLog(ERROR, "Cannot find Centreon host for site: ".$event->{site}." (".$options->{output}.")"); 
    }
    if ($count > 1) {
       writeLog(WARN, "Several hosts '".$event->{hostPattern}."%' have the same site name '".$event->{site}); 
    }
}

sub writeLog {
    my ($sev, $msg) = @_;
    if (!defined($sev) || !defined($msg) || ($sev eq DEBUG && !$options->{'verbose'})) {
        return;
    } 
    my ($sec, $min, $hour, $mday, $mon, $year, $wday, $yday, $isdst) = localtime();
    my $date = (1900 + $year)."-".($mon + 1 < 10 ? "0".($mon + 1) : $mon + 1)."-".($mday + 1 < 10 ? "0".($mday + 1) : $mday + 1);
    if (open (FH, '>>', $options->{'log-dir'}."/centreon-sdh-hc4.".$date.".log")) {
        print FH "[".localtime(Time::HiRes::gettimeofday)."] [PID:".$pid."] [".$sev."] ".(defined($options->{type}) ? "[".$options->{type}."] " : "").$msg."\n";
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


