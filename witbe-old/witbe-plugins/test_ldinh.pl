
#!/usr/bin/perl
use strict;
use warnings;
use LWP::UserAgent;
use HTTP::Request::Common qw(POST GET);
use JSON;

# === CONFIGURATION ===
my $maestro_url = 'https://opt-nc.cloud.witbe.net';  # URL HTTPS du serveur Witbe
my $proxy_url   = 'http://srv-proxy.intranet.opt:3128';  # Proxy Palo Alto
my $email       = 'api@witbe.net';  # Identifiant Witbe
my $password    = 'apiwitbe';       # Mot de passe Witbe

# === INITIALISATION ===
my $ua = LWP::UserAgent->new(
    ssl_opts => { verify_hostname => 0 },  # Désactive la vérification SSL
    timeout  => 20
);
$ua->proxy(['http', 'https'], $proxy_url);

# === AUTHENTIFICATION ===
my $auth_url = "$maestro_url/api/v1/sessions";
my $auth_payload = encode_json({ email => $email, password => $password });

my $auth_response = $ua->request(
    POST $auth_url,
    Content_Type => 'application/json',
    Content => $auth_payload
);

unless ($auth_response->is_success) {
    print "❌ Authentification échouée : " . $auth_response->status_line . "\n";
    print "Réponse brute : " . $auth_response->decoded_content . "\n";
    exit 1;
}

my $auth_data = decode_json($auth_response->decoded_content);
my $token = $auth_data->{authentication_token};
print "✅ Authentifié avec le token : $token\n";

# === RÉCUPÉRATION DES SCÉNARIOS ===
my $tasks_url = "$maestro_url/api/v1/tasks?summary=1&authentication_token=$token";
my $tasks_response = $ua->get($tasks_url);

unless ($tasks_response->is_success) {
    print "❌ Échec récupération des scénarios : " . $tasks_response->status_line . "\n";
    print "Réponse brute : " . $tasks_response->decoded_content . "\n";
    exit 1;
}

my $tasks_data = decode_json($tasks_response->decoded_content);
my $tasks = $tasks_data->{tasks};

# === AFFICHAGE DES SCÉNARIOS ===
foreach my $task (@$tasks) {
    my $name   = $task->{name}   // 'Inconnu';
    my $uuid   = $task->{uuid}   // 'N/A';
    my $status = $task->{status} // 'Indéfini';
    print "📋 $name (UUID: $uuid) - État : $status\n";
}
