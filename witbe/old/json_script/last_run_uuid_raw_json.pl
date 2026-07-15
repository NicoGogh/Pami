#!/usr/bin/perl
use strict;
use warnings;
use LWP::UserAgent;
use JSON;
use threads;
use threads::shared;

# Configuration API Witbe
my $proxy_url = "http://srv-proxy.intranet.opt:3128";
my $api_base = "https://opt-nc.cloud.witbe.net/api/v1";
my $username = 'api@witbe.net';
my $password = "apiwitbe";

# UUID du run à interroger (à renseigner en dur)
my $run_uuid = "31bb5441-972e-4a49-6e73-e9e0992b1f57";

# Création de l'agent utilisateur
my $ua = LWP::UserAgent->new;
$ua->proxy(['http', 'https'], $proxy_url);
$ua->ssl_opts( verify_hostname => 0, SSL_verify_mode => 0x00 );

# Authentification
my $auth_response = $ua->post(
    "$api_base/sessions",
    'Content-Type' => 'application/json',
    Content => encode_json({
        username => $username,
        password => $password
    })
);
die "Erreur d'authentification : " . $auth_response->status_line
    unless $auth_response->is_success;

my $auth_data = decode_json($auth_response->decoded_content);
my $token     = $auth_data->{authentication_token};

# Heartbeat en arrière-plan
my $heartbeat_active :shared = 1;
my $heartbeat_thread = threads->create(sub {
    while ($heartbeat_active) {
        my $hb_response = $ua->post("$api_base/heartbeats?authentication_token=$token");
        print "Heartbeat : " . $hb_response->status_line . "\n";
        sleep(30);
    }
});

# Calcul des timestamps
my $end_time = time() * 1000;
my $begin_time = $end_time - 900000;  # 1 minute avant

# Requête GET vers /metrics/results/{run_uuid}
my $report_url = "$api_base/metrics/results/$run_uuid?begin=$begin_time&end=$end_time&authentication_token=$token";
my $report_response = $ua->get($report_url);

if ($report_response->is_success) {
    print "JSON brut du rapport d'exécution :\n";
    print $report_response->decoded_content . "\n";
} else {
    warn "Erreur récupération rapport : " . $report_response->status_line . "\n";
}

# Arrêt du heartbeat et fermeture de session
$heartbeat_active = 0;
$heartbeat_thread->join;

my $logout_response = $ua->delete("$api_base/sessions?authentication_token=$token");
print "Session fermée : " . $logout_response->status_line . "\n";
