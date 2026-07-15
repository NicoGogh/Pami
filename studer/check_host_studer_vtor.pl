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
);

if (!$getOptError) {
    exitProgram(UNKNOWN, "Unknown option(s) or invalid values are specified. Check option --help");
}

if (defined($options->{help})) {
    print_help();
}

sub print_help {
    my $message = "Ce plugin interroge l'API de Studer Innotec pour vérifier l'état de connexion d'une installation.\n".
        "Available plugin options:\n".
        "installation (mandatory) ID of the installation.\n".
        "--help (optionnal) prints this help text.\n";
    exitProgram(UNKNOWN, $message);
}

if (!defined ($options->{'installation-id'})) {
    exitProgram(UNKNOWN, "Missing installation id");
}

# Hacher le mot de passe et le nom d'utilisateur
my $hashed_password = md5_hex($password);
my $hashed_login = sha256_hex($login);

# Construire l'URL de requête
my $uri = URI->new($url);
$uri->path("api/v1/installation/".$options->{'installation-id'});

# Ajouter les en-têtes d'authentification
$ua->default_header('PHASH' => $hashed_password);
$ua->default_header('UHASH' => $hashed_login);

# Envoyer la requête GET à l'API
$ua->proxy(['http', 'https'], 'http://srv-proxy.intranet.opt:3128');
my $response = $ua->get($uri);

my $state = OK;
my @outputs =();
my $pluginOutput = "";

# Vérifier le code de statut HTTP
if ($response->is_success) {
    # Décoder la réponse JSON
    my $data = JSON::PP->new->utf8->decode($response->content);

my $Iid = $options->{'installation-id'};

# Vérifier si la réponse renvoie "connected" à true
    if ($data->{connected}) {
        push @outputs, "[Installation-id: ".$Iid." is connected ]";
        $state = OK;
    } else {
        push @outputs, "[Installation-id: ".$Iid." is not connected ]";
        $state = CRITICAL;
    }

    $pluginOutput = ("Installation: ".$data->{name}.". ".join(", ",@outputs));
    exitProgram($state, $pluginOutput);

} else {
    # Afficher un message d'erreur
    exitProgram(CRITICAL, "HTTP error: ".$response->status_line);
}
