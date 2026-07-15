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
    name => "1.3.6.1.4.1.193.81.3.4.5.1.3.1.1",
    carrier_term_oper_status => "1.3.6.1.4.1.193.81.3.4.5.1.3.1.3",
    xpic_oper_status => "1.3.6.1.4.1.193.81.3.4.5.1.3.1.15",
    snir => "1.3.6.1.4.1.193.81.3.4.5.1.3.1.17",
    xpic => "1.3.6.1.4.1.193.81.3.4.5.1.3.1.18"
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
# Initialisation du message d'output et du code de retour du plugin
my $message = "";
my $code = OK;
# statut des interfaces
my $statuses = {
    carrier_term_oper_status => {
        1 => 'other',
        2 => 'down',
        3 => 'up',
        4 => 'degraded',
        5 => 'testing'
    },
    xpic_oper_status => {
        1 => 'OTHER',
        2 => 'LOCKED - XPI valid',
        3 => 'UNLOCKED - XPI is invalid',
        4 => 'MUTE - XPIC is muted',
        5 => 'NOT APPLICABLE - XPIC is disabled',
    }
};
# Vérification de l'état opérationnel du carrier termination
my $carrierTerminationStatus = MySnmpUtils::getSingleRequest($session, $oidDictionnary->{carrier_term_oper_status}.".".$options->{interface_id});
if ($carrierTerminationStatus eq "2") {
    MyUtils::exitProgram(CRITICAL, "Carrier termination operationnal status is down");
} elsif ($carrierTerminationStatus ne "3") {
    $code = WARNING;
    $message .= "[CarrierTerminationOperStatus: ".$statuses->{carrier_term_oper_status}->{$carrierTerminationStatus}."] ";
}
# Vérification de l'état opérationnel de l'interface 1 => down, 4 => unknown
my $xpiOperStatus = MySnmpUtils::getSingleRequest($session, $oidDictionnary->{xpic_oper_status}.".".$options->{interface_id});
if (looks_like_number($xpiOperStatus) && $xpiOperStatus == 3) {
    $code = WARNING;
    $message .= "[XPICLockingStatus: ".$statuses->{xpic_oper_status}->{$xpiOperStatus}."] ";
} elsif (looks_like_number($xpiOperStatus) && $xpiOperStatus == 1 || $xpiOperStatus > 3)  {
    $message .= "XPIC locking status is ".$statuses->{xpic_oper_status}->{$xpiOperStatus};
    MyUtils::exitProgram(UNKNOWN, $message);
    
}
# Récupération des valeurs SNIR et XPIC
my $snir = MySnmpUtils::getSingleRequest($session, $oidDictionnary->{snir}.".".$options->{interface_id});
my $xpic = MySnmpUtils::getSingleRequest($session, $oidDictionnary->{xpic}.".".$options->{interface_id});
$xpic = (looks_like_number($xpic) ? $xpic / 10 : $xpic);
$snir = (looks_like_number($snir) ? $snir / 10 : $snir);
# Message de sortie
my $unit="dB";
$message .= "SNIR: ".$snir." ".$unit.", XPIC: ".$xpic." ".$unit." | snir=".$snir.$unit." xpic=".$xpic.$unit;
MyUtils::exitProgram($code, $message);

1;