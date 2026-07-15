#!/usr/bin/perl
use strict;
use warnings;
use utf8;  
use Encode qw(encode_utf8);
use LWP::UserAgent;
use LWP::ConnCache; 
use JSON;
use POSIX qw(strftime);
use threads;
use threads::shared;
use Getopt::Long;

# --- FORCER L'AFFICHAGE CONSOLE EN UTF-8 ---
binmode(STDOUT, ":utf8");

# --- SÉCURITÉ : AUTO-KILL AU BOUT DE 5 MINUTES ---
alarm(300);

# ====================================================================
# ARGUMENTS LIGNE DE COMMANDE
# ====================================================================
my $verbose = 0;
GetOptions("verbose" => \$verbose);

# Fonction de troncature intelligente : nettoie et coupe proprement
sub smart_truncate {
    my ($str, $max_len) = @_;
    return "" unless defined $str;
    $str =~ s/[[:cntrl:]]/ /g; # Nettoyage caractères de contrôle invisibles
    if (length($str) > $max_len) {
        return substr($str, 0, $max_len - 3) . "...";
    }
    return $str;
}

# ====================================================================
# CONFIGURATION
# ====================================================================
my $proxy_url     = "http://srv-proxy.intranet.opt:3128";
# MODIFICATION 1 : Pointage vers le nouveau hub AI
my $api_base      = "https://opt-nc-ai.cloud.witbe.net/api/v1";
my $username      = 'api@witbe.net';
my $password      = "CqV98VlJj8k";

my $ua = LWP::UserAgent->new;
$ua->proxy(['http', 'https'], $proxy_url);
$ua->ssl_opts( verify_hostname => 0, SSL_verify_mode => 0x00 );
$ua->timeout(45);
$ua->conn_cache(LWP::ConnCache->new());

if ($verbose) {
    print "\n==========================================================================================================================================================\n";
    print "   INVENTAIRE WITBE : SANTÉ MATÉRIELLE & STATUT DU DERNIER RUN\n";
    print "==========================================================================================================================================================\n\n";
}

# --- 1. AUTHENTIFICATION & HEARTBEAT ---
print "[1/6] Authentification...\n" if $verbose;
my $auth_res = $ua->post("$api_base/sessions", 'Content-Type' => 'application/json', Content => encode_json({username=>$username, password=>$password}));
die "❌ Erreur Auth : " . $auth_res->status_line . "\n" unless $auth_res->is_success;
my $token = decode_json($auth_res->decoded_content)->{authentication_token};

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

# --- 2. TOPOLOGIE : LES INSTANCES ---
print "[2/6] Chargement de la configuration des scénarios et équipements...\n" if $verbose;
my $tasks_res = $ua->get("$api_base/tasks?authentication_token=$token");
die "❌ Erreur Tasks : " . $tasks_res->status_line . "\n" unless $tasks_res->is_success;
my $tasks = decode_json($tasks_res->decoded_content)->{tasks} // [];

# MODIFICATION 2 : Affichage brut de la réponse API pour le débogage
if ($verbose) {
    print "\n--- DEBUG BRUT API TASKS ---\n" . $tasks_res->decoded_content . "\n----------------------------\n\n";
}

my %inventory;
my %unique_device_ids; 

foreach my $t (@$tasks) {
    my $t_id   = $t->{id} // $t->{uuid};
    my $clean_name = $t->{name};
    $clean_name =~ s/^witbe_//i;

    my $inst_res = $ua->get("$api_base/tasks/$t_id/instances?authentication_token=$token");
    if ($inst_res->is_success) {
        my $instances = decode_json($inst_res->decoded_content)->{instances} // [];
        foreach my $inst (@$instances) {
            my $d_name = $inst->{device}->{name} // "Inconnu";
            my $d_id   = $inst->{device}->{id};
            $unique_device_ids{$d_id} = $d_name if defined $d_id;
            $inventory{$t_id}{$d_name} = { scenario => $clean_name, device => $d_name, status => "Aucun run (1h15)", date => "N/A", step => "-", found => 0, uuid => "", stop_ts => 0 };
        }
    }
}

# --- 3. INVENTAIRE MATÉRIEL ---
print "[3/6] Vérification détaillée de la santé matérielle... " if $verbose;
my %hw_devices;
my %hw_robots;

foreach my $d_id (keys %unique_device_ids) {
    print "." if $verbose; $| = 1;
    my $d_detail_res = $ua->get("$api_base/devices/$d_id?authentication_token=$token");
    if ($d_detail_res->is_success) {
        my $d_detail = decode_json($d_detail_res->decoded_content);
        my $d_name = $d_detail->{name} // $unique_device_ids{$d_id};
        
        my $d_verified_raw = $d_detail->{verified};
        my $d_adb_status = defined $d_verified_raw ? ($d_verified_raw ? "Verified" : "Unverified") : "Inconnu";
        my $d_op_status = (exists $d_detail->{status} && exists $d_detail->{status}->{operational_status}) ? ($d_detail->{status}->{operational_status}->{name} // "Inconnu") : "Inconnu";
        my $d_model = (exists $d_detail->{model}) ? ($d_detail->{model}->{name} // "Inconnu") : "Inconnu";
        
        my $d_provisioning = "N/A";
        if (exists $d_detail->{provisioning} && defined $d_detail->{provisioning}->{expires_at}) {
            $d_provisioning = $1 if $d_detail->{provisioning}->{expires_at} =~ /^(\d{4}-\d{2}-\d{2})/;
        }
        
        my $r_id = $d_detail->{robot_id} // $d_detail->{robot_uuid};
        $hw_devices{$d_name} = { adb => $d_adb_status, op_status => $d_op_status, model => $d_model, prov => $d_provisioning, robot_id => $r_id };
        
        if ($r_id && !exists $hw_robots{$r_id}) {
            my $r_detail_res = $ua->get("$api_base/robots/$r_id?authentication_token=$token");
            if ($r_detail_res->is_success) {
                my $r_detail = decode_json($r_detail_res->decoded_content);
                my $r_name = $r_detail->{name} // "Inconnu";
                my $r_conn = (exists $r_detail->{status} && exists $r_detail->{status}->{connection}) ? ($r_detail->{status}->{connection}->{name} // "Inconnu") : "Inconnu";
                my $r_license = $r_detail->{license_expiration} // "N/A";
                $r_license = $1 if $r_license =~ /^(\d{4}-\d{2}-\d{2})T/;
                $hw_robots{$r_id} = { name => $r_name, status => $r_conn, license => $r_license };
            }
        }
    }
}
print " OK\n" if $verbose;

sub find_deepest_error {
    my ($node) = @_;
    if (ref($node) eq 'ARRAY') {
        foreach my $child (reverse @$node) { my $res = find_deepest_error($child); return $res if $res; }
    } elsif (ref($node) eq 'HASH') {
        my $status = $node->{output_parameters}->{status} // $node->{status} // "";
        my $out = $node->{out} // "";
        if ((lc($status) eq 'nok' || lc($status) eq 'failure') || ($status eq "" && $out eq 'out_nok')) {
            if ($node->{path} && ref($node->{path}) eq 'ARRAY') { my $child_res = find_deepest_error($node->{path}); return $child_res if $child_res; }
            my $label = $node->{input_parameters}->{label} // $node->{name} // "Etape sans nom";
            if ($node->{input_parameters} && $node->{input_parameters}->{domElement} && $node->{input_parameters}->{domElement}->{label}) { 
                $label .= " (" . $node->{input_parameters}->{domElement}->{label} . ")"; 
            }
            return $label;
        }
    }
    return undef;
}

# --- 4. L'ASPIRATEUR GLOBAL ---
print "[4/6] Aspiration globale de l'historique... " if $verbose;
my $end_time   = time() * 1000;
my $begin_time = $end_time - 4500000; 
my $res = $ua->get("$api_base/metrics/results?limit=500&begin=$begin_time&end=$end_time&authentication_token=$token");

if ($res->is_success && $res->code != 204) {
    my $data = eval { decode_json($res->decoded_content) };
    if ($data) {
        my $runs = [];
        if (ref($data) eq 'HASH') { $runs = $data->{results} // $data->{data} // []; }
        elsif (ref($data) eq 'ARRAY') { $runs = $data; }

        foreach my $run (@$runs) {
            my $t_uuid = $run->{task_uuid} // $run->{metadata}->{task_uuid} // "";
            my $d_name = $run->{device_name} // $run->{metadata}->{device_name} // "";
            
            if (!$t_uuid) {
                my $r_name = $run->{scenario_name} // $run->{metadata}->{task_name} // $run->{metadata}->{scenario_name} // "";
                $r_name =~ s/^witbe_//i;
                foreach my $id (keys %inventory) {
                    my $first_d = (keys %{$inventory{$id}})[0];
                    if ($first_d && lc($inventory{$id}{$first_d}{scenario}) eq lc($r_name)) {
                        $t_uuid = $id; last;
                    }
                }
            }

            if ($t_uuid && exists $inventory{$t_uuid}{$d_name} && $inventory{$t_uuid}{$d_name}{found} == 0) {
                my $stop_ts = $run->{metadata}->{measure_stop_ts};
                $inventory{$t_uuid}{$d_name}{date}    = $stop_ts ? strftime("%Y-%m-%d %H:%M:%S", gmtime(($stop_ts / 1000) + (11 * 3600))) : "N/A";
                
                my $raw_status = $run->{status} // $run->{metadata}->{run_label} // "N/A";
                $raw_status =~ s/[[:cntrl:]]//g; 
                $raw_status =~ s/^\s+|\s+$//g; 
                $inventory{$t_uuid}{$d_name}{status}  = $raw_status;
                
                $inventory{$t_uuid}{$d_name}{found}   = 1;
                $inventory{$t_uuid}{$d_name}{stop_ts} = $stop_ts // 0;
                $inventory{$t_uuid}{$d_name}{uuid}    = $run->{metadata}->{measure_run_id} // $run->{uuid} // $run->{id} // $run->{metadata}->{uuid} // "";
            }
        }
    }
}
print " OK\n" if $verbose;

# --- 5. DIAGNOSTIC DES ERREURS ---
print "[5/6] Recherche des étapes bloquantes... " if $verbose;
foreach my $t_uuid (keys %inventory) {
    foreach my $d_name (keys %{$inventory{$t_uuid}}) {
        my $item = $inventory{$t_uuid}{$d_name};
        my $s_lc = lc($item->{status});
        
        if ($item->{found} == 1 && ($s_lc =~ /fail/ || $s_lc =~ /nok/ || $s_lc =~ /inconclusiv/)) {
            my $run_uuid = $item->{uuid};
            
            if ($run_uuid ne "") {
                my $detail_res = $ua->get("$api_base/metrics/results/$run_uuid?begin=$begin_time&end=$end_time&authentication_token=$token");
                if ($detail_res->is_success && $detail_res->code != 204) {
                    my $detail_data = eval { decode_json($detail_res->decoded_content) };
                    if ($detail_data) {
                        my $detail;
                        if (ref($detail_data) eq 'ARRAY') { $detail = $detail_data->[0]; }
                        elsif (ref($detail_data) eq 'HASH' && $detail_data->{results}) { $detail = $detail_data->{results}[0]; }
                        elsif (ref($detail_data) eq 'HASH') { $detail = $detail_data; }
                        
                        my $failed_step;
                        if ($detail && ref($detail) eq 'HASH' && $detail->{scenario} && $detail->{scenario}->{path}) {
                            $failed_step = find_deepest_error($detail->{scenario}->{path});
                        }
                        
                        $item->{step} = $failed_step // "Détail de l'erreur introuvable dans le JSON";
                    } else {
                        $item->{step} = "Impossible de parser la réponse détaillée Witbe";
                    }
                } else {
                    $item->{step} = "Erreur HTTP " . $detail_res->code . " lors de la requête";
                }
            } else {
                $item->{step} = "Impossible de récupérer le détail (UUID manquant)";
            }
        }
    }
}
print " OK\n\n" if $verbose;

# ====================================================================
# --- AFFICHAGE DES TABLEAUX (VERBOSE) ---
# ====================================================================
if ($verbose) {
    print "=" x 98 . "\n";
    printf "%-50s | %-20s | %-20s\n", "ROBOT", "CONNEXION", "LICENCE EXP.";
    print "=" x 98 . "\n";
    foreach my $r_id (sort { $hw_robots{$a}->{name} cmp $hw_robots{$b}->{name} } keys %hw_robots) {
        printf "%-50s | %-20s | %-20s\n", smart_truncate($hw_robots{$r_id}->{name}, 49), smart_truncate($hw_robots{$r_id}->{status}, 19), smart_truncate($hw_robots{$r_id}->{license}, 19);
    }
    
    print "\n" . "=" x 120 . "\n";
    printf "%-30s | %-15s | %-15s | %-15s | %-20s\n", "DEVICE", "ADB STATUT", "OP. STATUT", "MODELE", "EXP. PROFIL";
    print "=" x 120 . "\n";
    foreach my $d_name (sort keys %hw_devices) {
        my $dev = $hw_devices{$d_name};
        printf "%-30s | %-15s | %-15s | %-15s | %-20s\n", smart_truncate($d_name, 29), smart_truncate($dev->{adb}, 14), smart_truncate($dev->{op_status}, 14), smart_truncate($dev->{model}, 14), smart_truncate($dev->{prov}, 19);
    }
    
    my ($total_scenarios, $count_success, $count_failure, $count_other) = (0, 0, 0, 0);

    print "\n" . "=" x 155 . "\n";
    printf "%-51s | %-15s | %-17s | %-19s | %-40s\n", "SCENARIO", "DEVICE", "STATUT", "DATE (GMT+11)", "ÉTAPE EN ERREUR";
    print "=" x 155 . "\n";
    
    foreach my $t_uuid (keys %inventory) {
        foreach my $d_name (sort keys %{$inventory{$t_uuid}}) {
            my $item = $inventory{$t_uuid}{$d_name};
            
            $total_scenarios++;
            my $s_lc = lc($item->{status});
            if ($s_lc =~ /success/ || $s_lc =~ /ok/) { $count_success++; } 
            elsif ($s_lc =~ /fail/ || $s_lc =~ /nok/) { $count_failure++; } 
            else { $count_other++; }
            
            printf "%-51s | %-15s | %-17s | %-19s | %-40s\n", smart_truncate($item->{scenario}, 50), smart_truncate($item->{device}, 14), smart_truncate($item->{status}, 16), smart_truncate($item->{date}, 19), smart_truncate($item->{step}, 39);
        }
    }
    print "-" x 155 . "\n";
    print "📊 RÉSUMÉ GLOBAL :\n";
    print "   - Total Scénarios configurés : $total_scenarios\n";
    print "   - ✅ Success                 : $count_success\n";
    print "   - ❌ Failure                 : $count_failure\n";
    print "   - ⚠️ Autres                  : $count_other\n";
    print "=" x 155 . "\n\n";
}

# --- 6. SOUMISSION CENTREON ---
print "[6/6] Routage BDD et Injection Centreon...\n" if $verbose;
my $cmd_file  = "/var/lib/centreon-engine/rw/centengine.cmd";
my $hw_host   = "WITBE_HARDWARE";
my $timestamp = time();

# Cartographie BDD
my %service_mapping;
print "   -> Interrogation de la base Centreon pour le routage... " if $verbose;

# --- CONFIGURATION BDD CENTREON (Routage) ---
my $db_host = "192.168.87.221"; # Adresse du serveur de base de données
my $db_name = "centreon";
my $db_user = "noc_ro";
my $db_pass = "noc_ro";

# Recherche du binaire mysql + Paramètres complets avec mot de passe (-p) + FILTRE HOST
my $mysql_bin = (-x "/usr/bin/mysql") ? "/usr/bin/mysql" : "mysql";
my $mysql_cmd = "$mysql_bin -h '$db_host' -u '$db_user' -p'$db_pass' '$db_name' -sN -e \"SELECT s.service_description, h.host_name FROM host h JOIN host_service_relation hsr ON h.host_id = hsr.host_host_id JOIN service s ON hsr.service_service_id = s.service_id WHERE h.host_name LIKE 'WITBE-%' AND s.service_register = '1'\" 2>/dev/null";
my $sql_output = `$mysql_cmd`;

# === LE NOUVEAU CHEMIN DU CACHE (Sous-dossier tmp) ===
my $cache_file = "/usr/lib/centreon/plugins/optnc/witbe/tmp/witbe_mapping_cache.txt";
my $db_is_ok = 0; # Drapeau d'état pour le Watchdog

if (defined $sql_output && $sql_output ne "") {
    $db_is_ok = 1;
    # BDD OK : On peuple le mapping et on met à jour le cache local allégé
    open my $cfh, '>', $cache_file;
    foreach my $line (split /\n/, $sql_output) { 
        my ($svc, $hst) = split /\t/, $line; 
        if (defined $svc && defined $hst) {
            $service_mapping{$svc} = $hst;
            print $cfh "$svc\t$hst\n" if $cfh;
        }
    }
    if ($cfh) {
        close $cfh;
        # === FORCE LE PARTAGE DES DROITS ===
        chmod 0666, $cache_file;
    }
    print "OK (Mise à jour du cache)\n" if $verbose;
} else {
    # BDD DOWN : On tente de lire le cache de secours
    print "⚠️ ÉCHEC BDD. Tentative de lecture du cache local... " if $verbose;
    if (-e $cache_file) {
        open my $cfh, '<', $cache_file;
        while (my $line = <$cfh>) {
            chomp $line;
            my ($svc, $hst) = split /\t/, $line;
            $service_mapping{$svc} = $hst if defined $svc && defined $hst;
        }
        close $cfh;
        print "OK (Lecture depuis cache local)\n" if $verbose;
    } else {
        print "ÉCHEC (Aucun cache disponible. Fallback sur $hw_host)\n" if $verbose;
    }
}

my $cmd_fh;
my $can_write = 0;
if (-w $cmd_file) {
    open $cmd_fh, '>>', $cmd_file;
    $can_write = 1 if $cmd_fh;
}

if ($verbose) {
    if (!$can_write) {
        print "\n   ⚠️ AVERTISSEMENT : Impossible d'écrire dans $cmd_file (Droits insuffisants ou fichier manquant).\n";
        print "   🛠️ MODE SIMULATION (Voici les commandes qui auraient été envoyées) :\n\n";
    } else {
        print "\n   🚀 MODE DÉBOGAGE (Voici les commandes générées et envoyées) :\n\n";
    }
}

# A. Injection Robots
foreach my $r_id (keys %hw_robots) {
    my $code = ($hw_robots{$r_id}->{status} eq 'Available') ? 0 : 2;
    my $cmd = sprintf("[%d] PROCESS_SERVICE_CHECK_RESULT;%s;%s;%d;Connexion: %s | Licence: %s |\n", $timestamp, $hw_host, $hw_robots{$r_id}->{name}, $code, $hw_robots{$r_id}->{status}, $hw_robots{$r_id}->{license});
    print "      [CMD] $cmd" if $verbose;
    syswrite($cmd_fh, encode_utf8($cmd)) if $can_write;
}

# B. Injection Devices
foreach my $d_name (keys %hw_devices) {
    my $dev = $hw_devices{$d_name};
    my $code = ($dev->{adb} eq 'Verified') ? 0 : 2;
    my $cmd = sprintf("[%d] PROCESS_SERVICE_CHECK_RESULT;%s;%s;%d;Statut ADB: %s | Statut: %s | Modèle: %s | Profil: %s |\n", $timestamp, $hw_host, $d_name, $code, $dev->{adb}, $dev->{op_status}, $dev->{model}, $dev->{prov});
    print "      [CMD] $cmd" if $verbose;
    syswrite($cmd_fh, encode_utf8($cmd)) if $can_write;
}

# C. INJECTION DES SCÉNARIOS
foreach my $t_uuid (keys %inventory) {
    foreach my $d_name (keys %{$inventory{$t_uuid}}) {
        my $item    = $inventory{$t_uuid}{$d_name};
        my $s_name  = $item->{scenario};
        my $lc_stat = lc($item->{status});
        my $code    = 3;
        my $output  = "";

        my $r_id   = $hw_devices{$d_name}{robot_id} // "";
        my $r_stat = "Inconnu";
        my $r_name = "Inconnu";
        if ($r_id && exists $hw_robots{$r_id}) {
            $r_stat = $hw_robots{$r_id}{status};
            $r_name = $hw_robots{$r_id}{name};
        }
        my $d_adb = $hw_devices{$d_name}{adb} // "Inconnu";

        my $age_min = 99999;
        if ($item->{found} && $item->{stop_ts}) {
            $age_min = int(((time() * 1000) - $item->{stop_ts}) / 60000);
        }

        # Entonnoir décisionnel
        if ($r_stat ne 'Available') {
            $code = 3;
            $output = "$item->{date} | $item->{status} | $r_name $r_stat";
        } 
        elsif ($d_adb ne 'Verified') {
            $code = 3;
            $output = "$item->{date} | $item->{status} | $d_name $d_adb";
        } 
        elsif ($age_min > 35) {
            $code = 3;
            if ($item->{found}) {
                my $h = int($age_min / 60);
                my $m = int($age_min % 60);
                my $age_str = ($h > 0) ? "$h heure" . ($h>1?"s":"") . " et " : "";
                $age_str .= "$m minute" . ($m>1?"s":"");
                $output = "$item->{date} | $item->{status} | Dernier run il y a $age_str";
            } else {
                $output = "N/A | Aucun run | Dernier run introuvable (plus de 1h15)";
            }
        } 
        elsif ($lc_stat =~ /fail/ || $lc_stat =~ /nok/) {
            $code = 2;
            $output = "$item->{date} | FAILURE | Etape: $item->{step}";
        } 
        elsif ($lc_stat =~ /inconclusiv/) {
            $code = 1;
            $output = "$item->{date} | INCONCLUSIVE | Etape: $item->{step}";
        } 
        elsif ($lc_stat =~ /success/ || $lc_stat =~ /ok/) {
            $code = 0;
            $output = "$item->{date} | SUCCESS | Tout est opérationnel";
        } 
        else {
            $code = 3;
            $output = "$item->{date} | Le statut du dernier run est inconnu ($item->{status})";
        }

        # Nettoyage nom pour Centreon (Enlève tout après le 'X' du device)
        my $clean_d = $d_name;
        $clean_d =~ s/.*(X.*)/$1/;
        my $svc_key = $s_name . "_" . $clean_d;
        
        my $target_host = $service_mapping{$svc_key} // $hw_host;
        
        if ($verbose && !exists $service_mapping{$svc_key}) {
            print "      -> ⚠️ Service inconnu dans Centreon BDD : $svc_key (Routé vers $hw_host par défaut)\n";
        }
        
        my $cmd = sprintf("[%d] PROCESS_SERVICE_CHECK_RESULT;%s;%s;%d;%s |\n", $timestamp, $target_host, $svc_key, $code, $output);
        
        print "      [CMD] $cmd" if $verbose;
        syswrite($cmd_fh, encode_utf8($cmd)) if $can_write;
    }
}

# D. Injection Watchdog
my $watchdog_cmd;
if ($db_is_ok) {
    $watchdog_cmd = sprintf("[%d] PROCESS_SERVICE_CHECK_RESULT;LAUNCH_WITBE_CHECK;Witbe_Check_Watchdog;0;OK - Script execute avec succes | Cache BDD mis a jour.\\n", $timestamp);
} else {
    $watchdog_cmd = sprintf("[%d] PROCESS_SERVICE_CHECK_RESULT;LAUNCH_WITBE_CHECK;Witbe_Check_Watchdog;1;WARNING - Script execute mais BDD Centreon indisponible (Utilisation du cache local).\\n", $timestamp);
}
print "      [CMD] $watchdog_cmd\n" if $verbose;
syswrite($cmd_fh, encode_utf8($watchdog_cmd)) if $can_write;

if ($can_write) {
    close $cmd_fh;
}

# --- NETTOYAGE ---
$heartbeat_active = 0;
$heartbeat_thread->join;
$ua->delete("$api_base/sessions?authentication_token=$token");

print "\n✅ Terminé.\n" if $verbose;
