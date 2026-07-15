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

# ====================================================================
# INSPECTION CHIRURGICALE
# ====================================================================
print "--- RECHERCHE DE LA TÂCHE ET DE L'INSTANCE ---\n";
my $tasks_res = $ua->get("$api_base/tasks?authentication_token=$token");
my $target_task_id = "";

if ($tasks_res->is_success) {
    my $tasks = decode_json($tasks_res->decoded_content)->{tasks} // [];
    foreach my $t (@$tasks) {
        if ($t->{name} eq "Mobile-MyMobilis_Ouvrir_app _ Navigation _ Get_Out") {
            # CORRECTION : On s'assure d'extraire une chaîne de caractères
            my $raw_id = $t->{id} // $t->{uuid};
            if (ref($raw_id) eq 'ARRAY') {
                $target_task_id = $raw_id->[0];
            } else {
                $target_task_id = $raw_id;
            }
            
            print "✅ Tâche trouvée : " . $t->{name} . " (UUID: " . $target_task_id . ")\n";
            last;
        }
    }
}

if ($target_task_id ne "") {
    print "\n--- TÉLÉCHARGEMENT DU JSON DE SES INSTANCES ---\n";
    my $inst_res = $ua->get("$api_base/tasks/$target_task_id/instances?authentication_token=$token");
    if ($inst_res->is_success) {
        my $json_data = decode_json($inst_res->decoded_content);
        print to_json($json_data, { pretty => 1, utf8 => 1 }) . "\n";
    } else {
        print "❌ Erreur de requête : " . $inst_res->status_line . "\n";
    }
} else {
    print "❌ Tâche introuvable dans l'API.\n";
}

$ua->delete("$api_base/sessions?authentication_token=$token");
