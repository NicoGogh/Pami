#!/usr/bin/perl -w
use strict;
use warnings;
use HTTP::Request;
use HTTP::Headers;
use IO::Socket::SSL;
use Encode qw(decode encode FB_HTMLCREF);
use POSIX qw(strftime);
use URI;
use LWP::UserAgent;
use Getopt::Long;
use MIME::Base64;
use HTTP::Request::Common;

my $ua = LWP::UserAgent->new(ssl_opts => { SSL_verify_mode => SSL_VERIFY_NONE });
my $url = 'https://optnc.kasem.fr';
my $login = 'NOC-IA_MP';
my $password = 'L8KvYi3xAyN0wWpCgjpB';

# Constantes de statut
use constant {
    OK => 0,
    WARNING => 1,
    CRITICAL => 2,
    UNKNOWN => 3,
    PROGNAME => $0
};

# Fonction pour quitter le programme avec un code de sortie et un message
sub exitProgram {
    my ($code, $message) = @_;
    print $message . "\n";
    exit $code;
}

my $options = {};
my $getOptError = GetOptions ($options,
    "help",
    "description=s",
    "VariableId=s",
    "unit=s",
    "warning:s",
    "critical:s",
);

if (!$getOptError) {
    exitProgram(UNKNOWN, "Unknown option(s) or invalid values are specified. Check option --help");
}

if (defined($options->{help})) {
    print_help();
}

sub print_help {
    my $message = "Ce plugin interroge l'API de Kasem pour récupérer les Valeurs souhaitées.\n" .
        "Available plugin options:\n" .
        "description (mandatory) service checké.\n" .
        "VariableId (mandatory) Identifiant de la valeur souhaitée.\n" .
        "--unit (optionnel) unité de la valeur souhaitée.\n" .
        "--help (optionnel) prints this help text.\n" .
        "--warning (optionnel) warning threshold.\n" .
        "--critical (optionnel) critical threshold.\n";
    exitProgram(UNKNOWN, $message);
}

if (!defined($options->{'VariableId'})) {
    exitProgram(UNKNOWN, "Missing VariableId");
}

# Construire l'URL de requête
my $uri = URI->new($url);
$uri->path("/Kasem3/api/VariablesData/1/".$options->{'VariableId'} . "/Current");

# Ajouter les en-têtes d'authentification
$ua->default_header('Authorization' => 'Basic ' . encode_base64("$login:$password", ''));


# Envoyer la requête GET à l'API
$ua->proxy(['http', 'https'], 'http://srv-proxy.intranet.opt:3128');
#print "Request URL: ".$uri->as_string."\n";

# Envoyer la requête
my $response = $ua->get($uri);

my $state = OK;
my $result;
my $decimal_hours;

# Vérifier les codes de statut HTTP
if ($response->is_success) {
    # Obtenir la valeur directement à partir de la réponse et formater en format HH:MM
    $decimal_hours = sprintf("%.2f", $response->decoded_content);
    my $hours = int($decimal_hours);
    my $minutes = ($decimal_hours - $hours) * 60;

    # Formater en HH:MM
    $result = sprintf("%02d:%02d", $hours, $minutes);

    # Vérifier les seuils warning et critical
    if (defined($options->{warning}) and $options->{warning} ne "" and $decimal_hours >= $options->{warning}) {
        $state = WARNING;
    }
    if (defined($options->{critical}) and $options->{critical} ne "" and $decimal_hours >= $options->{critical}) {
        $state = CRITICAL;
    }

} else {
    # Afficher un message d'erreur en cas d'échec de la requête
    exitProgram(WARNING, "HTTP error: " . $response->status_line);
}

# Formater la sortie
my $output = $options->{'description'} . " " . $result;
$output .= " " . $options->{unit} if defined $options->{unit};

# Générer les données de performance
my $perfdata = sprintf(
    "%s=%s%s",
    $options->{'description'} =~ s/\s+/_/gr,  # Remplace les espaces par des underscores
    $decimal_hours,
    defined $options->{unit} ? $options->{unit} : ''
);


# Afficher la sortie et les données de performance
my $pluginOutput = "$output|$perfdata";
exitProgram($state, $pluginOutput);
