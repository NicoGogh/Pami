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
    actual_acm => "1.3.6.1.4.1.193.81.3.4.5.1.3.1.7"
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
# statut des interfaces
my $statuses = {
    carrier_term_oper_status => {
        1 => 'other',
        2 => 'down',
        3 => 'up',
        4 => 'degraded',
        5 => 'testing'
    },
    acm => {
        0  => 'none', 1  => 'qam4Strong', 2  => 'qam4Std', 3  => 'qam4Light',
        4  => 'qam16Strong', 5  => 'qam16Std', 6  => 'qam16Light',
        7  => 'qam32Strong', 8  => 'qam32Std', 9  => 'qam32Light',
        10 => 'qam64Strong', 11 => 'qam64Std', 12 => 'qam64Light',
        13 => 'qam128Strong', 14 => 'qam128Std', 15 => 'qam128Light',
        16 => 'qam256Strong', 17 => 'qam256Std', 18 => 'qam256Light',
        19 => 'qam512Strong', 20 => 'qam512Std', 21 => 'qam512Light',
        22 => 'qam1024Strong', 23 => 'qam1024Std', 24 => 'qam1024Light',
        25 => 'qam2048Strong', 26 => 'qam2048Std', 27 => 'qam2048Light',
        28 => 'qam4096Strong', 29 => 'qam4096Std', 30 => 'qam4096Light',
        31 => 'qam8192Strong', 32 => 'qam8192Std', 33 => 'qam8192Light',
        34 => 'qam16384Strong', 35 => 'qam16384Std', 36 => 'qam16384Light',
    }
};

# Initialisation du message d'output et du code de retour du plugin
my $message = "";
my $code = OK;

# Vérification de l'état opérationnel du carrier termination
my $carrierTerminationStatus = MySnmpUtils::getSingleRequest($session, $oidDictionnary->{carrier_term_oper_status}.".".$options->{interface_id});
if ($carrierTerminationStatus eq "2") {
    MyUtils::exitProgram(CRITICAL, "Carrier termination operationnal status is down");
} elsif ($carrierTerminationStatus ne "3") {
    $code = WARNING;
    $message .= "[CarrierTerminationOperStatus: ".$statuses->{carrier_term_oper_status}->{$carrierTerminationStatus}."] ";
}
my $actualACM = MySnmpUtils::getSingleRequest($session, $oidDictionnary->{actual_acm}.".".$options->{interface_id});
if (!defined($statuses->{acm}->{$actualACM})) {
    MyUtils::exitProgram(WARNING, $message.'ACM index '.$actualACM.' not supported')
}
my $qam =  $statuses->{acm}->{$actualACM};
$qam =~ s/^[^\d]+(\d+)[^\d]+$/$1/;
if (!looks_like_number($qam)) {
    MyUtils::exitProgram(UNKNOWN, "Error retrieving QAM info for: ".$statuses->{acm}->{$actualACM});
}
$message .= "Actual ACM: ".$statuses->{acm}->{$actualACM}." (".$qam." QAM) | actual_acm=".$qam."qam";
MyUtils::exitProgram($code, $message);

1;