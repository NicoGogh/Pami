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
    my $message = "Ce plugin interroge l'API de Studer Innotec pour récupérer les informations d'une installation STUDER.\n".
        "Available plugin options:\n".
        "installation (mandatory) ID of the installation.\n".
        "--help (optionnal) prints this help text.\n".
        "--warning (optionnal) warning threshold.\n".
        "--critical (optionnal) critical threshold.\n".
        "--check (mandatory) check to perform: 'voltage', 'soc', 'current', 'solar'.\n";
    exitProgram(UNKNOWN, $message);
}

if (!defined ($options->{'installation-id'})) {
    exitProgram(UNKNOWN, "Missing installation id");
}
if (!defined ($options->{'check'})) {
    exitProgram(UNKNOWN, "Missing check information, available options :'voltage', 'soc', 'current', 'solar'");
}

sub check {
    my ($options, $data, $check, $outputs, $metrics) = @_;
    my $state;
    my $block = $check eq 'solar' ? 'power' : 'battery';

    if (defined($options->{'check'}) && ($options->{'check'} eq $check)) {
        if (defined($data->{$block}->{$check})) {
            if (($data->{$block}->{$check}) eq 'NaN') {
            $state = WARNING;
            push @$outputs, "No result";
            }
            else {
                push @$outputs, ucfirst($check).": ".$data->{$block}->{$check}." ".$data->{$block}->{$check."Unit"};

                # Ajoute les métriques uniquement si la valeur n'est pas 'NaN'
                push @$metrics, ucfirst($check)."=".$data->{$block}->{$check}.$data->{$block}->{$check."Unit"};

                if (($options->{'critical'} ne "") && (($data->{$block}->{$check}) <= $options->{'critical'})) {
                    $state = CRITICAL;
                }
                elsif ((($options->{'warning'}) ne "") && (($data->{$block}->{$check}) <= $options->{'warning'})) {
                    $state = WARNING;
                }
                else {
                    $state = OK;
                }
            }
        }    
    else {
        push @$outputs, "No $check output";
        $state = CRITICAL;
    }
    return $state;
    }
}




# Hacher le mot de passe et le nom d'utilisateur
my $hashed_password = md5_hex($password);
my $hashed_login = sha256_hex($login);

# Construire l'URL de requête
my $uri = URI->new($url);
$uri->path("api/v1/installation/synoptic/".$options->{'installation-id'});

# Ajouter les en-têtes d'authentification
$ua->default_header('PHASH' => $hashed_password);
$ua->default_header('UHASH' => $hashed_login);

# Envoyer la requête GET à l'API
$ua->proxy(['http', 'https'], 'http://srv-proxy.intranet.opt:3128');
my $response = $ua->get($uri);

my $state = OK;
my @outputs =();
my @metrics = ();
my $pluginOutput = "";



# Vérifier le code de statut HTTP
if ($response->is_success) {
    # Décoder la réponse JSON
    my $data = JSON::PP->new->utf8->decode($response->content);

    # Vérifier la réponse
if ($options->{'check'} eq 'voltage') {
    $state = check($options, $data, 'voltage', \@outputs, \@metrics);
} elsif ($options->{'check'} eq 'soc') {
    $state = check($options, $data, 'soc', \@outputs, \@metrics);
} elsif ($options->{'check'} eq 'current') {
    $state = check($options, $data, 'current', \@outputs, \@metrics);
} elsif ($options->{'check'} eq 'solar') {
    $state = check($options, $data, 'solar', \@outputs, \@metrics);
}
 
    $pluginOutput = join(" ",@outputs)."|".join(" ",@metrics);
    exitProgram($state, $pluginOutput);

} else {
    # Afficher un message d'erreur
    exitProgram(CRITICAL, "HTTP error: ".$response->status_line);
}
