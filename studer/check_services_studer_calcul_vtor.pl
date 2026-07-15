#!/usr/bin/perl -w
use strict;
use warnings;
use Data::Dumper;
use HTTP::Request();
use HTTP::Headers;
use IO::Socket::SSL;
use Encode qw(decode encode FB_HTMLCREF);
use POSIX qw( strftime);
use URI;
use Digest::MD5 qw(md5_hex);
use Digest::SHA qw(sha256_hex);
use JSON::PP;
use LWP::UserAgent;
use Getopt::Long;
use Scalar::Util qw(looks_like_number);


my $ua = LWP::UserAgent->new(ssl_opts => { SSL_verify_mode => SSL_VERIFY_NONE });
my $url = 'https://api.studer-innotec.com/api/v1/installation/';
my $login = 'dt-cert-section-energie@opt.nc';
my $password = 'ENERGIETEL';

# Constantes de statut
use constant {
    OK => 0,
    WARNING => 1,
    CRITICAL => 2,
    UNKNOWN => 3,
    PROGNAME =>$0
};

#Fonction pour quitter le programme avec un code de sortie et un message
sub exitProgram {
    my ($code, $message) = @_;
    print $message."\n";
    exit $code;
}

my $options = {};
my $getOptError = GetOptions ($options,
    "help",
    "installation-id=s",
    "warning:s",
    "critical:s",
    "check=s",
);

if (!$getOptError) {
    exitProgram(UNKNOWN, "Unknown option(s) or invalid values are specified. Check option --help");
}

if (defined($options->{help})) {
    print_help();
}

sub print_help {
    my $message = "Ce plugin interroge l'API de Studer Innotec pour récupérer le courant utilisé d'une installation STUDER.\n".
        "Available plugin options:\n".
        "installation (mandatory) ID of the installation.\n".
        "--help (optionnal) prints this help text.\n".
        "--warning (optionnal) warning threshold.\n".
        "--critical (optionnal) critical threshold.\n".
        "--check (mandatory) check to perform: '11001' or '15001'.\n";
    exitProgram(UNKNOWN, $message);
}

if (!defined ($options->{'installation-id'})) {
    exitProgram(UNKNOWN, "Missing installation id");
}
my $check_info_id;
if (defined($options->{'check'})) {
    if ($options->{'check'} eq '11001') {
        $check_info_id = '11001';
    } elsif ($options->{'check'} eq '15001') {
        $check_info_id = '15001';
    } else {
        exitProgram(UNKNOWN, "Invalid value for --check. Use '11001' or '15001'.");
    }
} else {
    exitProgram(UNKNOWN, "Missing --check option. Use '11001' or '15001'.");
}


# Hacher le mot de passe et le nom d'utilisateur
my $hashed_password = md5_hex($password);
my $hashed_login = sha256_hex($login);

# Construire les URL de requête
my $uri_vt = URI->new($url);
my $uri_7001 = URI->new($url);

# Ajouter les paramètres d'URL échappés
$uri_vt->path("api/v1/installation/user-info/".$options->{'installation-id'});
$uri_vt->query_form(
    device => 'BSP1',
    infoId => $check_info_id,
);

$uri_7001->path("api/v1/installation/user-info/".$options->{'installation-id'});
$uri_7001->query_form(
    device => 'BSP1',
    infoId => '7001',
);

# Ajouter les en-têtes d'authentification
$ua->default_header('PHASH' => $hashed_password);
$ua->default_header('UHASH' => $hashed_login);

# Envoyer la requête GET à l'API
$ua->proxy(['http', 'https'], 'http://srv-proxy.intranet.opt:3128');
#print "Request_vt URL: ".$uri_vt->as_string."\n";
#print "Request_7001 URL: ".$uri_7001->as_string."\n";


my $response_vt = $ua->get($uri_vt);
my $response_7001 = $ua->get($uri_7001);

my $state = OK;
my @outputs =();
my @metrics = ();
my $pluginOutput = "";



# Vérifier les codes de statut HTTP
if (($response_vt->is_success) and ($response_7001->is_success)) {
    # Décoder les réponses JSON
    my $data_vt = JSON::PP->new->utf8->decode($response_vt->content);
    my $data_7001 = JSON::PP->new->utf8->decode($response_7001->content);

    # Vérifier si les valeurs sont vides
    if (!defined $data_vt->{floatValue} or !defined $data_7001->{floatValue}) {
        exitProgram(WARNING, "One or both values are empty.");
    }

    # Vérifier si les valeurs ne sont pas numériques
    if (!looks_like_number($data_vt->{floatValue}) or !looks_like_number($data_7001->{floatValue})) {
        exitProgram(WARNING, "One or both values are not numeric.");
    }

    # Vérifier la réponse
    if (($data_vt->{status} eq 'OK') and ($data_7001->{status} eq 'OK')) {
        $state = OK;
        my $result = $data_vt->{floatValue} - $data_7001->{floatValue};

        # Obtenir la valeur absolue
        $result = abs($result);

         # Tronquer à deux décimales
        $result = sprintf("%.2f", $result);

        push @outputs, "Courant utilisation: ".$result." A";
        push @metrics, "Courant_utilisation"."=".$result."A";

        # Vérifier les seuils warning et critical
        if (defined($options->{warning}) and $options->{warning} ne "" and $result >= $options->{warning}) {
        $state = WARNING;
        }
        if (defined($options->{critical}) and $options->{critical} ne "" and $result >= $options->{critical}) {
        $state = CRITICAL;
        }
    }

    else {
        $state = WARNING;
        exitProgram(WARNING, "One or both values are not valid.");
    }
 
    $pluginOutput = join(" ",@outputs)."|".join(" ",@metrics);
    exitProgram($state, $pluginOutput);

} else {
    # Afficher un message d'erreur
    exitProgram(WARNING, "HTTP error: info_vt".$response_vt->status_line." info_7001 ".$response_7001->status_line);
}
