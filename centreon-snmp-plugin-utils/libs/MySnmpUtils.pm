package MySnmpUtils;

use strict;
use warnings;
use Net::SNMP;
use XML::LibXML;
use FindBin;
use lib "$FindBin::Bin";

use MyUtils qw(exitProgram UNKNOWN OK);

use Exporter 'import';
our @EXPORT_OK = qw(
    getOidIndexForValue
    createSnmpSession
    getTable
    getSingleRequest
    handleSnmpRequestError
    printSNMPOptions
);

use constant {
    SNMPGET => "SNMPGET",
    SNMPWALK => "SNMPWALK"
};

sub getOidDictionnaryValuesXML {
    my ($session, $oidDictionnary) = (shift, shift);
    my $xml = XML::LibXML::Document->new('1.0', 'utf-8');
    my $data = $xml->createElement('data');
    $xml->setDocumentElement($data);
    my %data = ();
    my @ids = ();
    for my $key (keys %$oidDictionnary) {
        my $response = getTable($session, $oidDictionnary->{$key});
        if ($key eq "name") {
            @ids = keys %$response;
        }
        $data{$key} = $response;
    }
    for my $id (@ids) {
        my $occurrence = $xml->createElement('occurrence');
            $occurrence->setAttribute('index' => $id);
        while (my ($key, $values) = each(%data)) {
            if (defined($values->{$id})) {
                $occurrence->setAttribute($key, $values->{$id});
            } 
        }
        $data->appendChild($occurrence);
    }
    print $xml->toString(1);
    $session->close;
    exit OK;
}

sub getOidIndexForValue {
    my ($session, $interfaceNameOid, $nameToResolve) = @_;
    my $response = getTable($session, $interfaceNameOid);
    while (my ($id, $name) = each(%$response)) {
        if (lc($name) eq lc($nameToResolve)) {
            return $id;
        }
    }
    return undef;
}
sub createSnmpSession {
    my $options = shift;
    my ($session, $error);
    if ($options->{snmp_version} eq "2c") {
        if (!defined($options->{snmp_community})) {
            exitProgram(UNKNOWN, "Option --snmp-community is required for SNMP v2");
        }
        ($session, $error) = Net::SNMP->session(
            -hostname  => $options->{host},
            -version   => 'snmpv2c',
            -community => $options->{snmp_community},
            -timeout   => $options->{snmp_timeout} // 3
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
            -timeout   => $options->{snmp_timeout} // 3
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
        exitProgram(UNKNOWN, "SNMP session creation failed: ".$error);
    }
    return $session;
}
sub getTable {
    my ($session, $oid) = (shift, shift);
    my $valueFilter = undef;
    if (@_) {
        $valueFilter = shift;
    }
    my $response = $session->get_table(-baseoid => $oid);
    handleSnmpRequestError($session, $response, $oid, SNMPWALK);
    my %data = ();
    while(my ($key, $value) = each %$response) {
        $key =~ s/^.*\.(\d+)$/$1/;
        if (defined($valueFilter) && $valueFilter eq $value) {
            $data{$key}= $value;
        } elsif (!defined($valueFilter)) {
            $data{$key}= $value;
        }
    }
    return \%data;
}
sub getSingleRequest {
    my ($session, $oid) = @_;
    my $response =  $session->get_request(-varbindlist => [$oid]);
    handleSnmpRequestError($session, $response, $oid, SNMPGET);
    return $response->{$oid};

}

sub handleSnmpRequestError {
    my ($session, $response, $oid, $requestType) = @_;
    if(!defined($response) || (defined($session->error()) && $session->error() ne "")) {
        exitProgram(UNKNOWN, $requestType. " error : " . $session->error());
    }
    if ($requestType eq SNMPGET && defined($response->{$oid}) && (lc($response->{$oid}) eq "nosuchinstance"
    || lc($response->{$oid}) eq "nosuchname" || lc($response->{$oid}) eq "nosuchobject")) {
        exitProgram(UNKNOWN, "OID '".$oid."' introuvable dans la MIB");
    }
}
1;