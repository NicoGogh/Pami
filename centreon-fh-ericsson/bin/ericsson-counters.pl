#!/usr/bin/perl
use strict;
use warnings;
use Getopt::Long;
use FindBin;
use lib "$FindBin::Bin/../../centreon-snmp-plugin-utils/libs";
use MySnmpUtils;
use MyUtils qw (OK WARNING CRITICAL UNKNOWN);
use Scalar::Util qw(looks_like_number);

# dictionnaire d'OIDs pour la récupération des informations
my $oidDictionnary = {
    counter_index => ".1.3.6.1.4.1.193.81.2.4.22.1.1.2",
    counter_name => ".1.3.6.1.4.1.193.81.2.4.22.1.1.3",
    counter_unit => ".1.3.6.1.4.1.193.81.2.4.22.1.1.4",
    counter_state_index => ".1.3.6.1.4.1.193.81.2.4.22.2.1.2",
    counter_state_type => ".1.3.6.1.4.1.193.81.2.4.22.2.1.3",
    counter_state_value => ".1.3.6.1.4.1.193.81.2.4.22.2.1.4",
    ent_physical_name => ".1.3.6.1.2.1.47.1.1.1.1.7",
    ent_physical_descr => ".1.3.6.1.2.1.47.1.1.1.1.2"
#    snmpwalk -On -v 3 -u admin_user -l authNoPriv -a MD5 -A "ericsson" 10.214.54.3 .1.3.6.1.4.1.193.81.2.4.22.2.1.3
};

# Options en ligne de commande spécifiques à ce plugin
my @specificOptions = (
    "show-counters",
    "counter-name=s",
    "warning:i",
    "critical:i"
);
# Récupération des options en ligne de commande, les paramèters communs aux plugins SNMP sont spécifiés dans MyUtils
my $options = MyUtils::getCommonOptions(\@specificOptions);

if (defined($options->{help})) {
    print_help();
}

# Affichage de l'help, les paramètres communs aux plugins snmp sont spécifiés dans MyUtils
sub print_help {
    my $message = "Available plugin options:\n".
    MyUtils::getCommonOptionsHelp().
    "--show-counters               List in XML format all performance counter types of the host.\n".
    "--counter-name                (mandatory unless option --show-counters) Monitores a specific counter type.\n".
    "--warning <value>             (optionnal) Warning threshold (if not defined, SNMP treshold is used).\n".
    "--critical <value>            (optionnal) Critical threshold (if not defined, SNMP treshold is used).\n";
    print $message;
    exit UNKNOWN;
}

# Vérification des paramètres de connexion SNMP et création de la session SNMP v2 ou v3 
my $session = MySnmpUtils::createSnmpSession($options);

if (defined($options->{show_counters})) {
    # Affichage de la liste des compteurs de température
    my $oids = {
        name => $oidDictionnary->{counter_name},
        unit => $oidDictionnary->{counter_unit}
    };
    MySnmpUtils::getOidDictionnaryValuesXML($session, $oids);
    exit OK;
}
if (!defined($options->{counter_name}) || $options->{counter_name} eq "") {
    MyUtils::exitProgram(UNKNOWN, "Option --counter-name is required");
}
# Initialisation du message d'output et du code de retour du plugin
my $results = {};
my $temperatureIndexes = MySnmpUtils::getTable($session, $oidDictionnary->{counter_name}, $options->{counter_name});
if (!defined($temperatureIndexes) || !%$temperatureIndexes) {
    MyUtils::exitProgram(UNKNOWN, "No counter found for name ".$options->{counter_name});
}
while (my ($key, $value) = each %$temperatureIndexes) {
    my $deviceIndex = MySnmpUtils::getSingleRequest($session, $oidDictionnary->{counter_index}.".".$key);
    $results->{$key} = {
        counter_name => $value,
        counter_unit => MySnmpUtils::getSingleRequest($session, $oidDictionnary->{counter_unit}.".".$key),
        device_name => MySnmpUtils::getSingleRequest($session, $oidDictionnary->{ent_physical_name}.".".$deviceIndex),
        device_descr => MySnmpUtils::getSingleRequest($session, $oidDictionnary->{ent_physical_descr}.".".$deviceIndex)
    };
}
my $stateIndexes = MySnmpUtils::getTable($session, $oidDictionnary->{counter_state_index});
while(my ($key, $value) = each %$stateIndexes) {
    if (defined($results->{$value})) {
        my $stateType = MySnmpUtils::getSingleRequest($session, $oidDictionnary->{counter_state_type}.".".$key);
        my $stateTypeValue = MySnmpUtils::getSingleRequest($session, $oidDictionnary->{counter_state_value}.".".$key);
        $results->{$value}->{$stateType} = $stateTypeValue;
    }
}
my $message = "";
my $code = OK;
my $metrics = "";
while (my ($key, $value) = each %$results) {
    if (defined($value->{Current}) && looks_like_number($value->{Current})) {
        $message .= "[".$value->{device_descr}." (".$value->{device_name}.") : ".$value->{Current}." ".$value->{counter_unit}."] ";
        if (defined($options->{critical}) && looks_like_number($options->{critical}) && $options->{critical}) {
            $value->{Excessive} = $options->{critical};
        }
        if (defined($options->{warning}) && looks_like_number($options->{warning}) && $options->{warning}) {
            $value->{High} = $options->{warning};
        }
        if (defined($value->{Excessive}) && looks_like_number($value->{Excessive}) && $value->{Excessive} <= $value->{'Current'}) {
            $code = CRITICAL;
        } elsif (defined($value->{High}) && looks_like_number($value->{High}) && $value->{High} <= $value->{Current}) {
            $code = WARNING;
        }
        $metrics .= "'".$value->{counter_name}."_".$value->{device_descr}." ".$value->{device_name}."'=".$value->{Current}.$value->{counter_unit}.
                     (defined($value->{Excessive}) && looks_like_number($value->{High}) ? ';'.$value->{High} : ';').
                     (defined($value->{Excessive}) && looks_like_number($value->{Excessive}) ? ';'.$value->{Excessive} : ';').' ';
    }
}
chop($message);
chop($metrics);
if ($message eq "") {
    $message = "No counter found";
    $metrics = "";
    $code = UNKNOWN;
}

MyUtils::exitProgram($code, $message."|".$metrics);

1;