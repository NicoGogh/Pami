
#!/usr/bin/perl -w
use strict;
use warnings;
use HTTP::Request ();
use JSON::PP qw(encode_json decode_json);
use LWP::UserAgent;
use HTTP::Headers;
use IO::Socket::SSL;

# Configuration
my $api_url      = 'https://opt-nc.cloud.witbe.net';
my $api_email    = 'api@witbe.net';
my $api_password = 'apiwitbe';
my $proxy_url    = 'http://srv-proxy.intranet.opt:3128';

# Initialisation
my $ua = LWP::UserAgent->new(ssl_opts => { SSL_verify_mode => IO::Socket::SSL::SSL_VERIFY_NONE });
$ua->proxy(['http', 'https'], $proxy_url);

# Authentification
my $auth_data = {
    admin_user => {
        email    => $api_email,
        password => $api_password
    }
};

my $auth_response = $ua->request(HTTP::Request->new('POST', "$api_url/sessions?force=1", ['Content-Type' => 'application/json'], encode_json($auth_data)));
die "❌ Authentification échouée : " . $auth_response->status_line . "
" unless $auth_response->is_success;

my $auth_content = decode_json($auth_response->decoded_content);
my $token = $auth_content->{authentication_token} or die "❌ Token non reçu après authentification
";

# Récupération des scénarios
my $tasks_url = "$api_url/api/v1/tasks?summary=1&authentication_token=$token";
my $tasks_response = $ua->get($tasks_url);
die "❌ Échec récupération des scénarios : " . $tasks_response->status_line . "
" unless $tasks_response->is_success;

my $tasks_data = decode_json($tasks_response->decoded_content);
my $tasks = $tasks_data->{tasks};

# Affichage des scénarios
foreach my $task (@$tasks) {
    my $name = $task->{name} // 'Inconnu';
    my $uuid = $task->{uuid} // 'N/A';
    print "$name	$uuid
";
}
