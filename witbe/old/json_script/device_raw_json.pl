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


my $device_uuid = "f939abd6-370d-4386-89b7-2fd386cafccf"; ###Apple iPhone SE 2022
#my $device_uuid = "cf11fe43-9e95-4572-b30c-289301d98e76"; ###Samsung A55
#my $device_uuid = "afb0b306-c563-4731-bfcd-dcc8d36d6c69"; ###Chrome - X102
#my $device_uuid = "a9a0fce0-3e03-4293-abee-ab262853b152"; ###Chrome - Desktop - X102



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
    "$api_base/devices/$device_uuid?authentication_token=$token"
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


