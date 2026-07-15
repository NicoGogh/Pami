#!/usr/bin/perl
use strict;
use warnings;
use LWP::UserAgent;
use JSON;

# === CONFIGURATION ===
my $maestro_url = "https://opt-nc.cloud.witbe.net";
my $proxy_url   = "http://srv-proxy.intranet.opt:3128";
my $email       = 'api@witbe.net';
my $password    = "apiwitbe";

# === AGENT UTILISATEUR ===
my $ua = LWP::UserAgent->new;
$ua->proxy(['http', 'https'], $proxy_url);
$ua->ssl_opts( verify_hostname => 0, SSL_verify_mode => 0x00 );

# === AUTHENTIFICATION ===
print "🔐 Authentification en cours...\n";

my $auth_response = $ua->post(
    "$maestro_url/api/v1/sessions",
    'Content-Type' => 'application/json',
    Content        => encode_json({
        email    => $email,
        password => $password
    })
);

unless ($auth_response->is_success) {
    die "❌ Échec de l'authentification : " . $auth_response->status_line . "\n";
}

my $auth_data = decode_json($auth_response->decoded_content);
my $token     = $auth_data->{authentication_token};

print "✅ Token récupéré : $token\n";

# === RÉCUPÉRATION DES SCÉNARIOS ===
print "📦 Récupération des scénarios complets...\n";

my $tasks_response = $ua->get(
    "$maestro_url/api/v1/tasks?authentication_token=$token",
    'Content-Type' => 'application/json'
);

unless ($tasks_response->is_success) {
    die "❌ Échec de la récupération des tâches : " . $tasks_response->status_line . "\n";
}

# === EXPORT JSON ===
my $output_file = "tasks_full.json";
open my $fh, '>', $output_file or die "❌ Impossible d’écrire dans $output_file : $!\n";
print $fh $tasks_response->decoded_content;
close $fh;

print "📁 Export terminé : $output_file\n";
