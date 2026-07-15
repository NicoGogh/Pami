#!/usr/bin/perl
use strict;
use warnings;
use LWP::UserAgent;
use JSON;
use POSIX qw(strftime);
use Time::Piece;
use threads;
use threads::shared;

# Configuration pour se connecter à l'API WITBE
my $proxy_url     = "http://srv-proxy.intranet.opt:3128";
my $api_base      = "https://opt-nc.cloud.witbe.net/api/v1";
my $username      = 'api@witbe.net';
my $password      = "apiwitbe";

my $robot_uuid = "54b23949-b7ab-4884-901c-f6c0bea99ebc"; #witbox+
#my $robot_uuid = "d94fc31f-cba2-44c6-9847-e66e2b35f0be"; #witboxnet


##### Connexion à l'API WITBE

# Création de l'agent utilisateur
my $ua = LWP::UserAgent->new;
$ua->proxy(['http', 'https'], $proxy_url);
$ua->ssl_opts( verify_hostname => 0, SSL_verify_mode => 0x00 );

# Authentification
my $auth_response = $ua->post(
    "$api_base/sessions",
    'Content-Type' => 'application/json',
    Content        => encode_json({
        username => $username,
        password => $password
    })
);
die "Erreur d'authentification : " . $auth_response->status_line
    unless $auth_response->is_success;

my $auth_data = decode_json($auth_response->decoded_content);
my $token     = $auth_data->{authentication_token};

my $heartbeat_active :shared = 1;

my $heartbeat_thread = threads->create(sub {
    while ($heartbeat_active) {
        my $hb_response = $ua->post("$api_base/heartbeats?authentication_token=$token");
        if ($hb_response->is_success) {
            print "Heartbeat OK : " . $hb_response->status_line . "\n";
            print "Réponse API : " . $hb_response->decoded_content . "\n";
        } else {
            warn "Échec du heartbeat : " . $hb_response->status_line . "\n";
        }
        sleep(30);
    }
});

##########################
my $instances_response = $ua->get(
    "$api_base/robots/$robot_uuid?authentication_token=$token"
);

print $instances_response->decoded_content . "\n";


###########################

# Arrêt du heartbeat et fermeture de session
$heartbeat_active = 0;
$heartbeat_thread->join;

# Fermeture propre de la session Witbe
my $logout_response = $ua->delete("$api_base/sessions?authentication_token=$token");
if ($logout_response->is_success) {
    print "Session fermée correctement : " . $logout_response->status_line . "\n";
} else {
    warn "Échec de la fermeture de session : " . $logout_response->status_line . "\n";
}


