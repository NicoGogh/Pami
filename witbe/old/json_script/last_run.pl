#!/usr/bin/perl
use strict;
use warnings;
use LWP::UserAgent;
use JSON;

# ====================================================================
# CONFIGURATION
# ====================================================================
my $proxy_url     = "http://srv-proxy.intranet.opt:3128";
my $api_base      = "https://opt-nc.cloud.witbe.net/api/v1";
my $username      = 'api@witbe.net';
my $password      = "apiwitbe";

# Un UUID de run récupéré dans vos précédents logs
my $run_uuid      = "c92dfc88-9abf-4eca-794e-17dd78869014"; 

my $ua = LWP::UserAgent->new;
$ua->proxy(['http', 'https'], $proxy_url);
$ua->ssl_opts( verify_hostname => 0, SSL_verify_mode => 0x00 );

print "Authentification...\n";
my $auth_response = $ua->post(
    "$api_base/sessions",
    'Content-Type' => 'application/json',
    Content        => encode_json({ username => $username, password => $password })
);

die "❌ Erreur auth\n" unless $auth_response->is_success;
my $token = decode_json($auth_response->decoded_content)->{authentication_token};
print "✅ OK.\n\n";

print "--- INSPECTION DU RUN UUID : $run_uuid ---\n";
my $res = $ua->get("$api_base/metrics/results/$run_uuid?authentication_token=$token");

if ($res->is_success) {
    # On affiche le JSON formaté pour qu'il soit bien lisible
    my $json_data = decode_json($res->decoded_content);
    print to_json($json_data, { pretty => 1, utf8 => 1 }) . "\n";
} else {
    print "❌ Erreur lors de la récupération : " . $res->status_line . "\n";
    print "Message de l'API : " . $res->decoded_content . "\n";
}

$ua->delete("$api_base/sessions?authentication_token=$token");
