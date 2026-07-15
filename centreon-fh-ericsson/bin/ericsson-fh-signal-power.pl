#!/usr/bin/perl
use strict;
use warnings;
use Getopt::Long;
use FindBin;
use lib "$FindBin::Bin/../../centreon-snmp-plugin-utils/libs";
use Scalar::Util qw(looks_like_number);
use MySnmpUtils;
use MyUtils qw (OK WARNING CRITICAL UNKNOWN);

# dictionnaire d'OIDs pour la récupération des informations
my $oidDictionnary = {
    name => "1.3.6.1.2.1.31.1.1.1.1",
    admin_status => "1.3.6.1.2.1.2.2.1.7",
    oper_status => "1.3.6.1.2.1.2.2.1.8",
    descr => "1.3.6.1.2.1.2.2.1.2",
    current_output_power => "1.3.6.1.4.1.193.81.3.4.3.1.8.1.3",
    current_input_power => "1.3.6.1.4.1.193.81.3.4.3.1.8.1.7"
};

# Options en ligne de commande spécifiques à ce plugin
my @specificOptions = (
    "show-interfaces",
    "interface-name=s",
    "interface-id=s",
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
        "--show-interfaces             List in XML format all interfaces of the host.\n".
        "--interface-name <name>       Name of the interface to monitor.\n".
        "--interface-id <index>        Oid index of the interface.\n";
    print $message;
    exit UNKNOWN;
}
# Vérification des paramètres obligatoires spécifiques à ce plugin
if (!defined($options->{interface_name}) && !defined($options->{interface_id}) && !defined($options->{show_interfaces})) {
    MyUtils::exitProgram(UNKNOWN, "Option --interface-name or --show-interfaces or --interface-id is required");
}
# Vérification des paramètres de connexion SNMP et création de la session SNMP v2 ou v3 
my $session = MySnmpUtils::createSnmpSession($options);
if (defined($options->{show_interfaces})) {
    # Récupération de la liste des interfaces
    MySnmpUtils::getOidDictionnaryValuesXML($session, $oidDictionnary);
}

if (defined($options->{interface_name}) && !defined($options->{interface_id})) {
    # Récupération de l'index OID de l'interface à partir de son nom
    $options->{interface_id} = MySnmpUtils::getOidIndexForValue($session, $oidDictionnary->{name}, $options->{interface_name});
}
if (!defined($options->{interface_id}) || !$options->{interface_id}) {
    # L'interface n'a pas été trouvée
    MyUtils::exitProgram(UNKNOWN, "Interface ".$options->{interface_name}." not found");
}
if (!defined($options->{interface_name})) {
    # Récupération du nom de l'interface à partir de son index OID
    $options->{interface_name} = MySnmpUtils::getSingleRequest($session, $oidDictionnary->{name}.".".$options->{interface_id});
}
# Vérification de l'état d'administration de l'interface
my $adminStatus = MySnmpUtils::getSingleRequest($session, $oidDictionnary->{admin_status}.".".$options->{interface_id});
if ($adminStatus ne "1") {
    MyUtils::exitProgram(UNKNOWN, "Interface is administratively down");
}
# Vérification de l'état opérationnel de l'interface 1 => down, 4 => unknown
my $operStatus = MySnmpUtils::getSingleRequest($session, $oidDictionnary->{oper_status}.".".$options->{interface_id});
if ($operStatus ne "1" && $operStatus ne "4") {
    MyUtils::exitProgram(CRITICAL, "Interface operationnal status is down");
}
# Récupération de la puissance d'émission et de réception
my $currentOutputPower = MySnmpUtils::getSingleRequest($session, $oidDictionnary->{current_output_power}.".".$options->{interface_id});
my $currentInputPower = MySnmpUtils::getSingleRequest($session, $oidDictionnary->{current_input_power}.".".$options->{interface_id});
if (!looks_like_number($currentOutputPower) || !looks_like_number($currentInputPower)) {
    MyUtils::exitProgram(UNKNOWN, "Les puissances d'émission et de réception ne sont pas des valeurs numériques");
}
$currentInputPower /= 10;
# Message de sortie
my $unit="dBm";
my $isFarEnd = (substr($options->{interface_name}, 0, 1) eq 'F' ? 1 : 0);
my $message = ($operStatus eq "4" && !$isFarEnd ? "Statut opérationnel inconnu - " : "")."Emission: ".$currentOutputPower." ".$unit.", Réception: ".$currentInputPower." ".$unit.
    "| current_output_power=".$currentOutputPower.$unit." current_input_power=".$currentInputPower.$unit;
MyUtils::exitProgram(($operStatus eq "4" && !$isFarEnd ? WARNING : OK), $message);

1;