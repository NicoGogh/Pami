#!/usr/bin/perl
use strict;
use warnings;
use Getopt::Long;
use JSON::XS;

use XML::LibXML;
use Net::SNMP;
use Scalar::Util qw(looks_like_number);

use constant  {
    OK   => 0,
    WARNING   => 1,
    CRITICAL  => 2,
    UNKNOWN  => 3
};

sub exitProgram {
    my ($code, $message) = @_;
    print $message."\n";
    exit $code;
}

my $options = {};
my $getOptError = GetOptions ($options,
    "help",
    "host=s",
    "snmp-version=s",
    "snmp-community=s",
    "security-level=s",
    "snmp-username=s",
    "authpassphrase=s",
    "authprotocol=s",
    "privpassword=s",
    "privprotocol=s",
    "disco-format",
    "disco-show",
    "config-file=s"
);

if (defined($options->{help})) {
    print_help();
}

if (!$getOptError) {
    exitProgram(UNKNOWN, "Unknown option(s) or invalid values are specified. Check option --help");
}
sub print_help {
    my $message = "Available plugin options:\n".
        "--help                        Display this help message.\n".
        "--config-file <file>          (mandatory) OIDs configuration file.\n".
        "--host <host>                 (mandatory) IP address of host.\n".
        "--snmp-version <version>      (mandatory) SNMP version.\n".
        "--snmp-community <community>  SNMP community for SNMP v2.\n".
        "--security-level <level>      Security level for SNMP v3 (noAuthPriv|AuthNoPriv|AuthPriv).\n".
        "--snmp-username <user>            User for SNMP v3.\n".
        "--authpassphrase <password>     Password for SNMP v3.\n".
        "--authprotocol               Authentication protocol for SNMP v3 (MD5|SHA).\n".
        "--privpassword <password>    Privacy password for SNMP v3.\n".
        "--privprotocol               Privacy protocol for SNMP v3 (DES|AES).\n".
        "--disco-format                Handle disco format.\n".
        "--disco-show                  Handle disco show.\n";
    print $message;
    exit UNKNOWN;
}
# Remplacer les tirets par des underscores dans les clés de $options
foreach my $key (keys %$options) {
    my $new_key = $key;
    $new_key =~ s/-/_/g;
    if ($new_key ne $key) {
        $options->{$new_key} = delete $options->{$key};
    }
}
if (!defined($options->{config_file}) || !-r $options->{config_file}) {
    exitProgram(UNKNOWN, "Option --config-file is not defined or is not a readable file");
}
# parse config file and collect OIDs data
# oidConfigs is a hash with the following structure:
# {
#   "id" : { "oid" : "1.3.6.1.2.1.2.2.1.1" },
#    "name" : { "oid" : "1.3.6.1.2.1.31.1.1.1.1" },
#    "ifDescr" : { "oid" : "1.3.6.1.2.1.2.2.1.2", "filter" : "FH" },
#    "adminStatus" : { "oid" : "1.3.6.1.2.1.2.2.1.7" },
#    "operStatus" :  { "oid" : "1.3.6.1.2.1.2.2.1.8"}
# }
open(my $fh, '<', $options->{config_file});
my $jsonData = do { local $/; <$fh> };

close($fh);
my $json = JSON::XS->new;
my $oidConfigs;
eval {
    $oidConfigs = JSON::XS->new->decode($jsonData);
};
if ($@) {
    exitProgram(UNKNOWN, "Invalid JSON format in the config file");
}
foreach my $key (keys %$oidConfigs) {
    my $config = $oidConfigs->{$key};
    if (!defined($config->{oid})) {
        exitProgram(UNKNOWN, "Missing 'oid' attribute for key '$key' in the config file");
    }
}
# Setup XML document
my $xml = XML::LibXML::Document->new('1.0', 'utf-8');
my $data = $xml->createElement('data');
$xml->setDocumentElement($data);

# Handle disco format
if($options->{disco_format}){
    for my $element (keys %$oidConfigs) {
         my $node = $xml->createElement('element');
        $node->appendTextNode(lc($element));
        $data->appendChild($node);
    }
    print $xml->toString(1);
    exit OK;
}

# Handle disco show

if (!defined($options->{host})  || !defined($options->{snmp_version}) || !defined($options->{config_file})) {
    exitProgram(UNKNOWN, "Missing mandatory options");
}

if ($options->{snmp_version} ne "2c" && $options->{snmp_version} ne "3") {
    exitProgram(UNKNOWN, "Option --snmp-version must be 2c or 3");
}

if (defined($options->{disco_format}) && defined($options->{disco_show})) {
    exitProgram(UNKNOWN, "Options --disco-format and --disco-show are mutually exclusive");
}
my ($session, $error);
if ($options->{snmp_version} eq "2c") {
    if (!defined($options->{snmp_community})) {
        exitProgram(UNKNOWN, "Option --snmp-community is required for SNMP v2");
    }
    ($session, $error) = Net::SNMP->session(
        -hostname  => $options->{host},
        -version   => 'snmpv2c',
        -community => $options->{snmp_community}
    );
} elsif ($options->{snmp_version} eq "3") {
      if (!defined($options->{security_level})) {
        exitProgram(UNKNOWN, "Option --security-level is required for SNMP v3");
    }
    if (!defined($options->{snmp_username})) {
        exitProgram(UNKNOWN, "Option --snmp-username is required for SNMP v3");
    }
    my %args = (
        -hostname     => $options->{host},
        -version      => 'snmpv3',
        -username     => $options->{snmp_username},
        -authprotocol => $options->{authprotocol} // 'md5',
    );
    if ($options->{security_level} eq "authNoPriv") {
        if (!defined($options->{authpassphrase}) || !defined($options->{authprotocol})) {
            exitProgram(UNKNOWN, "Options --authpassphrase and --authprotocol are required for security level authNoPriv");
        }
        $args{-authpassword} = $options->{authpassphrase};
    } elsif ($options->{security_level} eq "authPriv") {
        if (!defined($options->{authpassphrase}) || !defined($options->{authprotocol}) || !defined($options->{privpassword}) || !defined($options->{privprotocol})) {
                exitProgram(UNKNOWN, "Options --authpassphrase, --authprotocol, --privpassword, and --privprotocol are required for security level authPriv");
        }
        $args{-authpassword} = $options->{authpassphrase};
        $args{-privprotocol} = $options->{privprotocol};
        $args{-privpassword} = $options->{privpassword};
    }
    ($session, $error) = Net::SNMP->session(%args);
}
if (!defined($session)) {
    exitProgram(UNKNOWN, "SNMP session creation failed: ".$error."\n");
}
# Iterate over oidConfigs
my %data = ();
my @ids = ();
for my $key (keys %$oidConfigs) {
    # Perform SNMP walk on the OID
    my $response = getTable($oidConfigs->{$key});
    if (!scalar(@ids)) {
        @ids = keys %$response;
    }
    $data{$key} = $response;
}
for my $id (@ids) {
    my $label = $xml->createElement('label');
    $label->setAttribute('index', $id);
    while (my ($key, $values) = each(%data)) {
          if (defined($values->{$id})) {
            $label->setAttribute($key, $values->{$id});
          } 
    }
    $data->appendChild($label);
}

print $xml->toString(1);
$session->close;
exit OK;

sub getTable {
    my ($oidConfig) = @_;
    my $response = $session->get_table(-baseoid => $oidConfig->{oid});
    handleSnmpRequestError($session, $response, $oidConfig->{oid}, "SNMP walk");
    my %data = ();
    while(my ($key, $value) = each %$response) {
        $key =~ s/^.*\.(\d+)$/$1/;
        $data{$key}= $value;
    }
    return \%data;
}

sub handleSnmpRequestError{
    my ($session, $response ,$oid, $requestedValueLibelle) = @_;

    if(!defined($response)){
        die("Une erreur est apparu lors de la requete pour : $requestedValueLibelle, erreur : " . $session->error());
    }
}
1;