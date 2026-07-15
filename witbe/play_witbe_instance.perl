#!/usr/bin/perl
use strict;
use warnings;
use utf8;  
use Encode qw(encode_utf8);
use LWP::UserAgent;
use LWP::ConnCache; 
use JSON::PP;
use threads;
use threads::shared;
use Getopt::Long;

# --- FORCER L'AFFICHAGE CONSOLE EN UTF-8 ---
binmode(STDOUT, ":utf8");
binmode(STDERR, ":utf8");

# ====================================================================
# ARGUMENTS LIGNE DE COMMANDE
# ====================================================================
my $scenario_name = "";
my $pause         = 0;
my $resume        = 0;
my $verbose       = 0;

GetOptions(
    "scenario_name=s" => \$scenario_name,
    "pause"           => \$pause,
    "resume"          => \$resume,
    "verbose"         => \$verbose
);

# --- VÉRIFICATION DES PARAMÈTRES ---
if ($scenario_name eq "") {
    die "❌ Erreur : Le paramètre -scenario_name est obligatoire.\n";
}
if ($pause && $resume) {
    die "❌ Erreur : Vous ne pouvez pas utiliser -pause et -resume en même temps.\n";
}
if (!$pause && !$resume) {
    die "❌ Erreur : Vous devez obligatoirement choisir une action : -pause OU -resume.\n";
}

my $action_label = $pause ? "Mise en pause (Désactivation)" : "Reprise (Réactivation)";

print "============================================================\n";
print "   GESTION WITBE (VIA INSTANCES) : $action_label\n";
print "============================================================\n\n";
print "Cible : $scenario_name\n";

# ====================================================================
# CONFIGURATION RESEAU & JSON
# ====================================================================
my $proxy_url = "http://srv-proxy.intranet.opt:3128";
my $api_base  = "https://opt-nc.cloud.witbe.net/api/v1";
my $username  = 'api@witbe.net';
my $password  = "apiwitbe";

my $ua = LWP::UserAgent->new;
$ua->proxy(['http', 'https'], $proxy_url);
$ua->ssl_opts( verify_hostname => 0, SSL_verify_mode => 0x00 );
$ua->timeout(45);
#$ua->conn_cache(LWP::ConnCache->new()); 

my $json = JSON::PP->new->utf8(1);
my $target_state = $pause ? JSON::PP::false : JSON::PP::true;

# --- 1. AUTHENTIFICATION & HEARTBEAT ---
print "[1/4] Authentification...\n";
my $auth_payload = { username => $username, password => $password };
my $auth_res = $ua->post("$api_base/sessions", 'Content-Type' => 'application/json', Content => $json->encode($auth_payload));
die "❌ Erreur d'authentification : " . $auth_res->status_line . "\n" unless $auth_res->is_success;
my $token = $json->decode($auth_res->decoded_content)->{authentication_token};
print "      ✅ Succès.\n\n";

my $heartbeat_active :shared = 1;
my $heartbeat_thread = threads->create(sub {
    my $thread_ua = LWP::UserAgent->new;
    $thread_ua->proxy(['http', 'https'], $proxy_url);
    $thread_ua->ssl_opts( verify_hostname => 0, SSL_verify_mode => 0x00 );
    while ($heartbeat_active) {
        $thread_ua->post("$api_base/heartbeats?authentication_token=$token");
        for (my $i = 0; $i < 30; $i++) { last if !$heartbeat_active; sleep(1); }
    }
});

# --- 2. RECHERCHE DE LA TACHE ---
print "[2/4] Recherche de la Tâche...\n";
my $tasks_res = $ua->get("$api_base/tasks?authentication_token=$token");

if (!$tasks_res->is_success) {
    $heartbeat_active = 0; $heartbeat_thread->join;
    die "❌ Erreur API Tasks : " . $tasks_res->status_line . "\n";
}

my $tasks = $json->decode($tasks_res->decoded_content)->{tasks} // [];
my $target_task_uuid = "";

foreach my $t (@$tasks) {
    my $t_name = $t->{name} // "";
    my $clean_name = $t_name;
    $clean_name =~ s/^witbe_//i;
    
    if (lc($t_name) eq lc($scenario_name) || lc($clean_name) eq lc($scenario_name)) {
        $target_task_uuid = $t->{id} // $t->{uuid};
        last;
    }
}

if ($target_task_uuid eq "") {
    $heartbeat_active = 0; $heartbeat_thread->join;
    $ua->delete("$api_base/sessions?authentication_token=$token");
    die "❌ Scénario introuvable.\n";
}
print "      ✅ Trouvé (UUID: $target_task_uuid)\n\n";

# --- 3. RECHERCHE DES INSTANCES ---
print "[3/4] Recherche des Instances...\n";
my $inst_res = $ua->get("$api_base/tasks/$target_task_uuid/instances?authentication_token=$token");

if (!$inst_res->is_success) {
    $heartbeat_active = 0; $heartbeat_thread->join;
    $ua->delete("$api_base/sessions?authentication_token=$token");
    die "❌ Impossible de récupérer les instances : " . $inst_res->status_line . "\n";
}

my $instances = $json->decode($inst_res->decoded_content)->{instances} // [];
my @target_instances;

foreach my $inst (@$instances) {
    push @target_instances, $inst;
}
print "      ✅ " . scalar(@target_instances) . " instance(s) trouvée(s).\n\n";

# --- 4. APPLICATION DE L'ACTION ---
print "[4/4] Application de la $action_label...\n";

foreach my $inst (@target_instances) {
    my $inst_uuid = $inst->{id} // $inst->{uuid};
    my $device_name = $inst->{device}->{name} // "Inconnu";

    # === VÉRIFICATION DE L'ÉTAT ACTUEL ===
    my $is_currently_active = $inst->{properties}->{automatic} ? 1 : 0;
    my $wants_to_be_active  = $resume ? 1 : 0;

    if ($is_currently_active == $wants_to_be_active) {
        my $state_str = $resume ? "déjà active" : "déjà en pause";
        print "      ⏩ Instance $device_name ($inst_uuid) : $state_str. Action ignorée.\n";
        next; 
    }

    # Modification ultra-propre de la clé 'automatic'
    $inst->{properties}->{automatic} = $target_state;

    # NOUVELLE STRUCTURE : Plus de wrapper "instance", on envoie directement "properties" à la racine !
    my $payload = {
        properties => $inst->{properties},
        authentication_token => $token
    };

    my $json_payload = $json->encode($payload);
    
    # Affichage d'un bout du JSON généré pour vérifier que tout est là
    print "      [DEBUG] Envoi : " . substr($json_payload, 0, 80) . "...\n" if $verbose;

    my $update_res = $ua->put(
        "$api_base/tasks/$target_task_uuid/instances/$inst_uuid",
        'Content-Type' => 'application/json',
        Content => $json_payload
    );

    if ($update_res->is_success) {
        my $icon = $pause ? "⏸️" : "▶️";
        print "      $icon Instance $device_name ($inst_uuid) : SUCCÈS\n";
    } else {
        print "      ❌ Instance $device_name ($inst_uuid) : ÉCHEC (" . $update_res->status_line . ")\n";
        print "         " . $update_res->decoded_content . "\n";
    }
}
print "\n";

# --- NETTOYAGE ---
$heartbeat_active = 0;
$heartbeat_thread->join;
$ua->delete("$api_base/sessions?authentication_token=$token");
