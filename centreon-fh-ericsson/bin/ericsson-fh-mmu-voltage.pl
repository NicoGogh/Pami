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
    mmu_rau_supply_voltage => "1.3.6.1.4.1.193.81.3.4.2.1.1.1.12",
    mmu_amm_slot_position => "1.3.6.1.4.1.193.81.3.4.2.1.1.1.7",
#    snmpwalk -On -v 3 -u admin_user -l authNoPriv -a MD5 -A "ericsson"  10.214.54.3 1.3.6.1.4.1.193.81.3.4.2.1.1.1.12
};
my $voltageDictionnary = {
    1 => 'other',
    2 => 'p55V',
    3 => 'm48V',
    4 => 'p24V' 
};

# Récupération des options en ligne de commande, les paramèters communs aux plugins SNMP sont spécifiés dans MyUtils
my @specificOptions = ();
my $options = MyUtils::getCommonOptions(\@specificOptions);

if (defined($options->{help})) {
    print_help();
}

# Affichage de l'help, les paramètres communs aux plugins snmp sont spécifiés dans MyUtils
sub print_help {
    my $message = "Available plugin options:\n".
    MyUtils::getCommonOptionsHelp();
    print $message;
    exit UNKNOWN;
}

# Vérification des paramètres de connexion SNMP et création de la session SNMP v2 ou v3 
my $session = MySnmpUtils::createSnmpSession($options);

# Initialisation du message d'output et du code de retour du plugin
my $voltages = MySnmpUtils::getTable($session, $oidDictionnary->{mmu_rau_supply_voltage});
if (!defined($voltages) || !%$voltages) {
    MyUtils::exitProgram(UNKNOWN, "No valid supply voltage info found.");
}
my $message = "";
my $counter = 0;
while (my ($key, $value) = each %$voltages) {
    if (looks_like_number($value) && $value > 0 && defined($voltageDictionnary->{$value})) {
        my $slot = MySnmpUtils::getSingleRequest($session, $oidDictionnary->{mmu_amm_slot_position}.".".$key);
        if (defined($slot) && looks_like_number($slot) && $slot > 0) {
            $message .= "[AMM slot ".$slot.": ".$voltageDictionnary->{$value}."] ";
        } else {
            $message .= "[unknown slot: ".$voltageDictionnary->{$value}."] ";
        }
    }
}
if ($message eq "") {
    MyUtils::exitProgram(UNKNOWN, "No valid supply voltage info found.");
}
chop($message);
MyUtils::exitProgram(OK, $message);

1;