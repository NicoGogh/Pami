#!/usr/bin/perl
use strict;
use warnings;
use utf8;  
use Encode qw(encode_utf8);
use LWP::UserAgent;
use JSON::PP;
use threads;
use threads::shared;
use Getopt::Long;

# --- FORCER L'AFFICHAGE CONSOLE EN UTF-8 ---
binmode(STDOUT, ":utf8");
binmode(STDERR, ":utf8");

my $verbose = 0;
GetOptions("verbose" => \$verbose);

print "============================================================\n";
print "   ORCHESTRATEUR WITBE : SYNCHRONISATION DES MAINTENANCES\n";
print "============================================================\n\n";

# ====================================================================
# 1. CONFIGURATION
# ====================================================================
my $cache_file = "/usr/lib/centreon/plugins/optnc/witbe/tmp/witbe_mapping_cache.txt";

# Base de données Centreon
my $db_host = "192.168.87.221";
my $db_user = "noc_ro";
my $db_pass = "noc_ro";
my $db_name = "centreon_storage";

# API Witbe
my $proxy_url = "http://srv-proxy.intranet.opt:3128";
my $api_base  = "https://opt-nc.cloud.witbe.net/api/v1";
my $username  = 'api@witbe.net';
my $password  = "apiwitbe";

my $ua = LWP::UserAgent->new;
$ua->proxy(['http', 'https'], $proxy_url);
$ua->ssl_opts( verify_hostname => 0, SSL_verify_mode => 0x00 );
$ua->timeout(45);
# $ua->conn_cache(LWP::ConnCache->new()); # DÉSACTIVÉ POUR CONTOURNER LE PROXY

my $json = JSON::PP->new->utf8(1);

# ====================================================================
# 2. CHARGEMENT DU CACHE CENTREON
# ====================================================================
print "[1/5] Lecture du référentiel des services passifs...\n";
my %passive_services;
my %active_scenarios; # Pour optimiser et ne chercher que les tâches utiles sur Witbe

if (-e $cache_file) {
    open my $cfh, '<', $cache_file or die "❌ Impossible d'ouvrir $cache_file : $!\n";
    while (my $line = <$cfh>) {
        chomp $line;
        my ($svc, $hst) = split /\t/, $line;
        if (defined $svc && defined $hst) {
            $passive_services{$svc} = $hst;
            # On extrait le nom du scénario (ex: Tcrm_Creation-Suppression-Contrat_Chrome depuis le svc complet)
            if ($svc =~ /^(.*)_(X\d+)$/) {
                $active_scenarios{lc($1)} = 1;
            }
        }
    }
    close $cfh;
    print "      ✅ " . scalar(keys %passive_services) . " services référencés.\n\n";
} else {
    die "❌ Le fichier cache $cache_file est introuvable. Exécutez check_witbe.pl d'abord.\n";
}

# ====================================================================
# 3. INTERROGATION SQL DES ÉTATS DE DOWNTIME
# ====================================================================
print "[2/5] Récupération globale des états de maintenance...\n";
my %downtime_states;

my $mysql_bin = (-x "/usr/bin/mysql") ? "/usr/bin/mysql" : "mysql";
my $mysql_cmd = "$mysql_bin -h '$db_host' -u '$db_user' -p'$db_pass' '$db_name' -sN -e \"SELECT name, in_downtime FROM resources WHERE parent_name LIKE 'WITBE-%' AND enabled = 1;\" 2>/dev/null";
my $sql_output = `$mysql_cmd`;

if (defined $sql_output && $sql_output ne "") {
    foreach my $line (split /\n/, $sql_output) {
        my ($svc_name, $in_downtime) = split /\t/, $line;
        if (defined $svc_name && defined $in_downtime) {
            # Résolution des doublons fantômes : Si le service existe déjà, on garde la valeur la plus haute (1 gagne sur 0)
            if (!exists $downtime_states{$svc_name} || $in_downtime > $downtime_states{$svc_name}) {
                $downtime_states{$svc_name} = $in_downtime;
            }
        }
    }
    print "      ✅ États récupérés avec succès.\n\n";
} else {
    die "❌ Échec de la requête SQL ou aucune donnée retournée.\n";
}

# ====================================================================
# 4. AUTHENTIFICATION API WITBE
# ====================================================================
print "[3/5] Authentification API Witbe...\n";
my $auth_payload = { username => $username, password => $password };
my $auth_res = $ua->post("$api_base/sessions", 'Content-Type' => 'application/json', Content => $json->encode($auth_payload));
die "❌ Erreur d'authentification : " . $auth_res->status_line . "\n" unless $auth_res->is_success;
my $token = $json->decode($auth_res->decoded_content)->{authentication_token};
print "      ✅ Connecté.\n\n";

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

# ====================================================================
# 5. ORCHESTRATION ET SYNCHRONISATION DES INSTANCES
# ====================================================================
print "[4/5] Analyse des tâches et synchronisation...\n";

my $tasks_res = $ua->get("$api_base/tasks?authentication_token=$token");
if (!$tasks_res->is_success) {
    $heartbeat_active = 0; $heartbeat_thread->join;
    die "❌ Erreur API Tasks : " . $tasks_res->status_line . "\n";
}

my $tasks = $json->decode($tasks_res->decoded_content)->{tasks} // [];

foreach my $t (@$tasks) {
    my $t_name = $t->{name} // "";
    my $scenario_name = $t_name;
    $scenario_name =~ s/^witbe_//i;

    # On ignore les tâches Witbe qui ne sont pas référencées dans Centreon
    next unless exists $active_scenarios{lc($scenario_name)};

    my $t_uuid = $t->{id} // $t->{uuid};
    
    # Récupération des instances pour cette tâche
    my $inst_res = $ua->get("$api_base/tasks/$t_uuid/instances?authentication_token=$token");
    next unless $inst_res->is_success;
    
    my $instances = $json->decode($inst_res->decoded_content)->{instances} // [];
    
    foreach my $inst (@$instances) {
        my $inst_uuid = $inst->{id} // $inst->{uuid};
        my $device_name = $inst->{device}->{name} // "Inconnu";
        
        # Extraction de la balise X (ex: Chrome-X105 -> X105)
        my $clean_d = $device_name;
        $clean_d =~ s/.*(X.*)/$1/;
        
        # Reconstruction de la clé Service Centreon
        my $svc_key = $scenario_name . "_" . $clean_d;
        
        # Si cette instance spécifique est surveillée par Centreon
        if (exists $downtime_states{$svc_key}) {
            my $is_in_downtime = $downtime_states{$svc_key}; # 1 (Maintenance) ou 0 (Normal)
            
            # Logique inverse : Si maintenance=1, on veut automatic=0 (pause)
            my $wants_to_be_active  = ($is_in_downtime == 1) ? 0 : 1;
            my $is_currently_active = $inst->{properties}->{automatic} ? 1 : 0;
            
            if ($is_currently_active == $wants_to_be_active) {
                my $state_str = $wants_to_be_active ? "Actif" : "En Pause";
                print "      ⏩ $svc_key : Déjà $state_str. Action ignorée.\n" if $verbose;
                next; 
            }
            
            # Application du changement
            my $action_label = $wants_to_be_active ? "▶️ REPRISE" : "⏸️ PAUSE";
            print "      $action_label : $svc_key...\n";
            
            $inst->{properties}->{automatic} = $wants_to_be_active ? JSON::PP::true : JSON::PP::false;
            my $payload = { properties => $inst->{properties}, authentication_token => $token };
            
            my $update_res = $ua->put(
                "$api_base/tasks/$t_uuid/instances/$inst_uuid",
                'Content-Type' => 'application/json',
                Content => $json->encode($payload)
            );
            
            if (!$update_res->is_success) {
                print "         ❌ ÉCHEC (" . $update_res->status_line . ")\n";
            }
        }
    }
}
print "\n";

# ====================================================================
# NETTOYAGE
# ====================================================================
print "[5/5] Fermeture de la session...\n";
$heartbeat_active = 0;
$heartbeat_thread->join;
$ua->delete("$api_base/sessions?authentication_token=$token");

print "✅ Synchronisation terminée avec succès.\n";
