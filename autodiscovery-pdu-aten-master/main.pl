use strict;
use warnings;
use Getopt::Long;
use XML::LibXML;
use Net::SNMP;
use Scalar::Util qw(looks_like_number);

require('/usr/lib/centreon/plugins/optnc/autodiscovery-pdu-aten-master/config.pl');

# get pdu aten config from config.pl
our(%modelsAten);

my ($hostname, $snmp_version, $snmp_community, $disco_format, $disco_show, $mode);

# get script arguments
GetOptions(
    "mode=s"           => \$mode,
    "hostname=s"       => \$hostname,
    "snmp-version=s"   => \$snmp_version,
    "snmp-community=s" => \$snmp_community,
    "disco-format"     => \$disco_format,
    "disco-show"       => \$disco_show,
);

if(!defined($hostname)){
    die("Vous devez fournir un hostname (--hostname)")
}

if(!defined($snmp_community)){
    die("Vous devez fournir une communauté (--snmp-community)")
}

if(!defined($snmp_version)){
    die("Vous devez founir un version snmp (--snmp-version)")
}

if($snmp_version eq "2c"){
    $snmp_version = 2;
}

if($snmp_version != 1 && $snmp_version != 2){
    die("Vous devez founir un version snmp valide (1 ou 2c)")
}

if(!defined($disco_show) && !defined($disco_format)){
    die("Vous devez définir une option (--disco-show ou --disco-format)")
}

if(defined($disco_show) && defined($disco_format)){
    die("Vous devez définir une seul option (--disco-show ou --disco-format) et non les deux en même temps")
}

# Setup XML document
my $xml = XML::LibXML::Document->new('1.0', 'utf-8');
my $data = $xml->createElement('data');
$xml->setDocumentElement($data);

# Handle disco format
if($disco_format){
    for my $element ('id','status','name', 'oid') {
        my $node = $xml->createElement('element');
        $node->appendTextNode($element);
        $data->appendChild($node);
    }
    print $xml->toString(1);
    exit;
}

# Handle disco show
if($disco_show){
    my ($session, $error) = Net::SNMP->session(
        -hostname  => $hostname,
        -version   => $snmp_version,
        -community => $snmp_community,
    );

    if (!defined($session)) {
        die("Une erreur est apparu lors de la connection snmp: $error\n");
    }

    my $currentModel = getCurrentModel(\%modelsAten, $session);

    if(!defined($currentModel)){
        die("L'hote que vous recherchez ne correspond a aucun model PDU Aten disponible dans la configuration")
    }

    my $currentConfig = $modelsAten{$currentModel};
    my $outletNumberOid = $currentConfig->{outletNumber};
    my $outletNumberResponse = $session->get_request(-varbindlist => [$outletNumberOid]);

    handleSnmpRequestError($session, $outletNumberResponse, $outletNumberOid, "nombre de prise");

    my $outletNumber = $outletNumberResponse->{$outletNumberOid};

    for my $index (1..$outletNumber) {

        # Retrieving the OIDs from the config and appending the outlet ID at the end
        my $statusOid = $currentConfig->{outletStatus}.".".$index;
        my $nameOid = $currentConfig->{outletName}.".".$index;

        # Retrieval of information with SNMP get request
        my $statusResponse = $session->get_request(-varbindlist => [$statusOid]);

        handleSnmpRequestError($session, $statusResponse, $statusOid, "statut de la prise");

        my $nameResponse = $session->get_request(-varbindlist => [$nameOid]);

        handleSnmpRequestError($session, $nameResponse, $nameOid, "nom de la prise");

        # Extracting data from the Hash
        my $status = $statusResponse->{$statusOid};
        my $name = $nameResponse->{$nameOid};

        # set Oid field
        my $outletOid =  $currentConfig->{outletOid}.".".($index + 1). "."."0";

        # Adding data to the XML
        my $label = $xml->createElement('label');
        $label->setAttribute('id', $index);
        $label->setAttribute('status', $status);
        $label->setAttribute('name', $name);
        $label->setAttribute('oid', $outletOid);
        $data->appendChild($label);
    }

    $session->close;
    print($xml->toString(1));
}

# Iterate on each model in config to get PDU model for requested hote
sub getCurrentModel {
    my ($modelAten, $session) = @_;
    my $currentModel = undef;
    foreach my $model (keys %{$modelAten}){
        my $modelOid = $modelAten->{$model}->{"modelName"};
        my $result = $session->get_request(-varbindlist => [$modelOid]);
        if(!defined($result)){
            next
        }
        my $resultModel = $result->{$modelOid};
        if($resultModel ne $model){
            next
        }
        $currentModel = $resultModel;
        last;
    }
    return $currentModel;
}

sub handleSnmpRequestError{
    my ($session, $response ,$oid, $requestedValueLibelle) = @_;

    if(!defined($response)){
        die("Une erreur est apparu lors de la requete pour : $requestedValueLibelle, erreur : " . $session->error());
    }

    if($response->{$oid} eq "noSuchInstance" || $response->{$oid} eq "noSuchObject" ){
        die("Impossible de récupérer la valeur de : $requestedValueLibelle : avec l'OID : $oid");
    }
}
1;