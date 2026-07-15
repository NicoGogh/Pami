#!/usr/bin/perl
use strict;
use warnings;
use LWP::UserAgent;
use JSON;
use Data::Dumper; # Plus robuste que to_json pour le debug
use threads;
use threads::shared;

# Configuration
my $proxy_url     = "http://srv-proxy.intranet.opt:3128";
my $api_base      = "https://opt-nc.cloud.witbe.net/api/v1";
my $username      = 'api@witbe.net';
my $password      = "apiwitbe";

# On cible l'UUID que tu as fourni
my $scenario_uuid = "c6400cf3-066d-4fe2-98b5-2b951e352eeb";

# Initialisation Agent
my $ua = LWP::UserAgent->new;
$ua->proxy(['http', 'https'], $proxy_url);
$ua->ssl_opts( verify_hostname => 0, SSL_verify_mode => 0x00 );

print "--- CONNEXION API ---\n";
my $auth_response = $ua->post(
    "$api_base/sessions",
    'Content-Type' => 'application/json',
    Content        => encode_json({ username => $username, password => $password })
);

die "Erreur d'authentification\n" unless $auth_response->is_success;
my $token = decode_json($auth_response->decoded_content)->{authentication_token};
print "✅ Authentifié.\n\n";

# Heartbeat pour garder la session
my $heartbeat_active :shared = 1;
my $heartbeat_thread = threads->create(sub {
    while ($heartbeat_active) {
        $ua->post("$api_base/heartbeats?authentication_token=$token");
        sleep(30);
    }
});

print "--- RÉCUPÉRATION DE LA TASK ---\n";
my $task_response = $ua->get("$api_base/tasks/$scenario_uuid?authentication_token=$token");

if ($task_response->is_success) {
    # On décode le JSON en une structure Perl
    my $task_data = decode_json($task_response->decoded_content);
    
    print "STRUCTURE BRUTE DE LA TASK (Via Data::Dumper) :\n";
    print "---------------------------------------------\n";
    # Data::Dumper affiche tout sans planter sur les objets '0' ou '1'
    print Dumper($task_data);
    print "---------------------------------------------\n\n";
    
    # Tentative d'identification des noms
    print "RECHERCHE DES NOMS :\n";
    foreach my $key (sort keys %$task_data) {
        if ($key =~ /name|scenario|project|file|label/i) {
            printf "Clé potentielle : [%s] => Valeur : %s\n", $key, $task_data->{$key} // "NULL";
        }
    }
} else {
    print "❌ Erreur lors de la récupération de la task : " . $task_response->status_line . "\n";
}

# Arrêt propre
print "\n--- FERMETURE ---\n";
$heartbeat_active = 0;
$heartbeat_thread->join;
$ua->delete("$api_base/sessions?authentication_token=$token");
print "Fait.\n";
