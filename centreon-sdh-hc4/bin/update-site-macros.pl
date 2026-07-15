#!/usr/bin/perl -w
use strict;
use warnings;
use Getopt::Long;
use Data::Dumper;
use Cwd 'abs_path';
use DBI;

my $programFolder = abs_path($0);
$programFolder =~ s/\/bin\/[a-z\-\.]+$//;

require $programFolder."/etc/config.pm";
use vars qw($centreonDb $glpiDb);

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

sub handleDbError {
    exitProgram(UNKNOWN, shift);
}

my $options = {};
my $getOptError = GetOptions ($options,
    "help",
    "--verbose"
);

if (!$getOptError) {
    exitProgram(UNKNOWN, "Unknown option(s) or invalid values are specified. Check option --help");
}
if (defined($options->{'help'})) {
    print_help();
}
sub print_help {
    my $message = "Available plugin options:\n".
        "--verbose                (optionnal) DEBUG mode. Prints SQL queries.\n";
    print $message;
    exit UNKNOWN;
}
my $centreon = connectDB($centreonDb, $centreonDb->{'centreon_db'});
my $glpi = connectDB($glpiDb, $glpiDb->{'db'});

queryDB($centreon, "SET character_set_connection=utf8");
queryDB($centreon, "SET NAMES utf8");
queryDB($glpi, "SET character_set_connection=utf8");
queryDB($glpi, "SET NAMES utf8");

getHosts(getSites());

# Database connection
sub connectDB {
    my $config = shift;
    my $dbName = shift;
    if (!defined($config) || !defined($config->{"type"}) || !defined($config->{"host"})
        || !defined($dbName) || !defined($config->{"user"}) || !defined($config->{"password"})) {
        exitProgram(UNKNOWN,  "Missing database connection parameters in config file");
    }
    my $connect_str = "DBI:".$config->{"type"}.":"."database=".$dbName.";host=".$config->{"host"};
    $connect_str .= (defined($config->{'socket'}) ? ";mysql_socket=".$config->{'socket'} : "");
    $config->{"password"} = ($config->{"password"} eq "" ? undef : $config->{"password"} );

    my $instance= DBI->connect(
        $connect_str,
        $config->{"user"},
        $config->{"password"},
        { "RaiseError" => 1, "PrintError" => 1, "AutoCommit" => 1, HandleError => \&handleDbError }
    );
    
    if (!defined($instance)) {
        exitProgram(UNKNOWN, "Cannot connect to database ".$dbName);
    }
    return $instance;
}

# Database query
sub queryDB {
    my ($instance, $query) = @_;
    print $query."\n" if $options->{'verbose'};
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

sub getHosts {
    my $sites = shift;
    my $query = "SELECT host_name, host_id FROM host WHERE host_name LIKE 'BAT-TEC-%' OR host_name LIKE 'HC4-CSN-%' OR host_name LIKE 'HC4-CNE-%'";
    my $sth = queryDB($centreon, $query);
    my %results = ();
    while(my $row = $sth->fetchrow_hashref()) {
        my @trigram = split('-', $row->{host_name});
        if (scalar(@trigram) < 3 || $trigram[1] eq "") {
            print "ERREUR : Trigramme introuvable pour : ".$row->{host_name};
            next;
        }
        setMacros($row,  $sites->{$trigram[2]});
    }
}

sub setMacros() {
    my ($host, $macroValue) = @_;
    if (!defined($macroValue)) {
        print "Trigramme introuvable pour : ".$host->{host_name}."\n";
        return;
    }
    my $query = "SELECT h.host_id, s.host_macro_value as HKSITE ".
        "FROM host h,  on_demand_macro_host s".
        " WHERE h.host_id=".$host->{host_id}.
            " AND  s.host_host_id = h.host_id AND s.host_macro_name = '\$_HOSTHKSITE\$'";
    my $sth = queryDB($centreon,$query);
    if (my $row = $sth->fetchrow_hashref()) {
        $query = "UPDATE on_demand_macro_host ".
                    "SET host_macro_value='".$macroValue."' ".
                    "WHERE host_macro_name='\$_HOSTHKSITE\$' AND host_host_id = ".$host->{host_id};
        queryDB($centreon,$query);
    } else {
        $query = "INSERT INTO on_demand_macro_host (host_host_id, host_macro_name, host_macro_value)".
            " VALUES (".$host->{host_id}.", '\$_HOSTHKSITE\$',  '".$macroValue."')";
        queryDB($centreon,$query);
    }
}

sub getSites {
    my $query = "SELECT gref.name as HKSITE, gref.rbd_supervisionlabelalarmeshk as HKLABEL, loc.name as location ".
        "FROM  glpi_plugin_genericobject_refsitesbatidts as gref, glpi_locations as loc ".
        "WHERE gref.locations_id = loc.id";
    my $sth = queryDB($glpi, $query);
    my %results = ();
    while(my $row = $sth->fetchrow_hashref()) {
        my @trigram = split(' - ', $row->{location});
        if (scalar(@trigram) < 2 || $trigram[0] eq "") {
            print "Trigramme introuvable pour : ".$row->{location}."\n";
            next;
        }
        $row->{'HKLABEL'} =~ s/\s*\|\s*/\;/g;
        $row->{'HKLABEL'} =~ s/^\;//g;
        $row->{'HKLABEL'} =~ s/\;$//g;
        if (defined($results{$trigram[0]})) {
            $results{$trigram[0]} .= $row->{HKSITE}."|".(defined($row->{HKLABEL}) && $row->{HKLABEL} ne "" ? $row->{HKLABEL}."|" : "");
        } else {
            $results{$trigram[0]} = "|".$row->{HKSITE}."|".(defined($row->{HKLABEL}) && $row->{HKLABEL} ne "" ? $row->{HKLABEL}."|" : "");
        }
    }
    return \%results;
}
