#!/usr/bin/perl
use strict;
use warnings;
use LWP::UserAgent;
use LWP::ConnCache; 
use JSON;
use POSIX qw(strftime);
use threads;
use threads::shared;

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
$ua->timeout(45);

# LEVIER 1 : Keep-Alive (Turbo Réseau)
$ua->conn_cache(LWP::ConnCache->new());

print "\n==========================================================================================================================================================\n";
print "   INVENTAIRE WITBE : SANTÉ MATÉRIELLE & STATUT DU DERNIER RUN (HYPER-OPTIMISÉ)\n";
print "==========================================================================================================================================================\n\n";

# --- 1. AUTHENTIFICATION & HEARTBEAT ---
print "[1/5] Authentification...\n";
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
        for (my $i = 0; $i < 30; $i++) {
            last if !$heartbeat_active; 
            sleep(1);
        }
    }
});

# --- 2. TOPOLOGIE : LES INSTANCES (Scénarios et IDs des Devices) ---
print "[2/5] Chargement de la configuration des scénarios et équipements...\n";
my $tasks_res = $ua->get("$api_base/tasks?authentication_token=$token");
die "❌ Erreur Tasks : " . $tasks_res->status_line . "\n" unless $tasks_res->is_success;
my $tasks = decode_json($tasks_res->decoded_content)->{tasks} // [];

my %inventory;
my %unique_device_ids; 

foreach my $t (@$tasks) {
    my $t_id   = $t->{id} // $t->{uuid};
    my $t_name = $t->{name};
    my $clean_name = $t_name;
    $clean_name =~ s/^witbe_//i;

    my $inst_res = $ua->get("$api_base/tasks/$t_id/instances?authentication_token=$token");
    if ($inst_res->is_success) {
        my $instances = decode_json($inst_res->decoded_content)->{instances} // [];
        foreach my $inst (@$instances) {
            my $d_name = $inst->{device}->{name} // "Inconnu";
            my $d_id   = $inst->{device}->{id};
            
            $unique_device_ids{$d_id} = $d_name if defined $d_id;

            $inventory{$t_id}{$d_name} = {
                scenario => $clean_name, device => $d_name, status => "Aucun run (1h15)",
                date => "N/A", step => "-", found => 0, uuid => ""
            };
        }
    }
}

# --- 3. INVENTAIRE MATÉRIEL (ADB Statut & Connexion) ---
print "[3/5] Vérification détaillée de la santé matérielle... ";
my %hw_devices;
my %hw_robots;

foreach my $d_id (keys %unique_device_ids) {
    print "."; $| = 1;
    my $d_detail_res = $ua->get("$api_base/devices/$d_id?authentication_token=$token");
    if ($d_detail_res->is_success) {
        my $d_detail = decode_json($d_detail_res->decoded_content);
        my $d_name = $d_detail->{name} // $unique_device_ids{$d_id};
        
        # Extraction du champ "verified" pour le statut ADB
        my $d_verified_raw = $d_detail->{verified};
        my $d_adb_status = "Inconnu";
        if (defined $d_verified_raw) {
            $d_adb_status = $d_verified_raw ? "Verified" : "Unverified";
        }
        
        $hw_devices{$d_name} = $d_adb_status;
        
        # Récupération de l'ID du robot associé
        my $r_id = $d_detail->{robot_id} // $d_detail->{robot_uuid};
        if ($r_id && !exists $hw_robots{$r_id}) {
            my $r_detail_res = $ua->get("$api_base/robots/$r_id?authentication_token=$token");
            if ($r_detail_res->is_success) {
                my $r_detail = decode_json($r_detail_res->decoded_content);
                my $r_name = $r_detail->{name} // "Inconnu";
                my $r_conn = $r_detail->{status}->{connection}->{name} // "Inconnu";
                
                # On ne garde que le nom et la connexion
                $hw_robots{$r_id} = { name => $r_name, status => $r_conn };
            }
        }
    }
}
print " OK\n";


# --- FONCTION RÉCURSIVE POUR LES ERREURS (Mobiles) ---
sub find_deepest_error {
    my ($node) = @_;
    if (ref($node) eq 'ARRAY') {
        foreach my $child (@$node) { my $res = find_deepest_error($child); return $res if $res; }
    } elsif (ref($node) eq 'HASH') {
        my $status = $node->{output_parameters}->{status} // $node->{status} // "";
        if (lc($status) eq 'nok' || lc($status) eq 'failure') {
            if ($node->{path} && ref($node->{path}) eq 'ARRAY') {
                my $child_res = find_deepest_error($node->{path}); return $child_res if $child_res;
            }
            my $label = $node->{input_parameters}->{label} // $node->{name} // "Etape sans nom";
            if ($node->{input_parameters} && $node->{input_parameters}->{domElement} && $node->{input_parameters}->{domElement}->{label}) {
                $label .= " (" . $node->{input_parameters}->{domElement}->{label} . ")";
            }
            return $label;
        }
    }
    return undef;
}

# --- 4. L'ASPIRATEUR GLOBAL (Scénarios) ---
print "[4/5] Aspiration globale de l'historique (limit=500)... ";
my $end_time   = time() * 1000;
my $begin_time = $end_time - 4500000; # 1h15

my $url = "$api_base/metrics/results?limit=500&begin=$begin_time&end=$end_time&authentication_token=$token";
my $res = $ua->get($url);

if ($res->is_success && $res->code != 204) {
    my $runs = eval { decode_json($res->decoded_content) };
    $runs = $runs->{results} // $runs->{data} // $runs if ref($runs) eq 'HASH';
    
    if (ref($runs) eq 'ARRAY') {
        foreach my $run (@$runs) {
            my $run_task_uuid = $run->{task_uuid} // $run->{metadata}->{task_uuid} // "";
            my $d_name        = $run->{device_name} // $run->{metadata}->{device_name} // "";
            
            if (!$run_task_uuid) {
                my $r_name = $run->{scenario_name} // $run->{metadata}->{task_name} // $run->{metadata}->{scenario_name} // "";
                $r_name =~ s/^witbe_//i;
                foreach my $t_id (keys %inventory) {
                    my $first_d = (keys %{$inventory{$t_id}})[0];
                    if ($first_d && lc($inventory{$t_id}{$first_d}{scenario}) eq lc($r_name)) {
                        $run_task_uuid = $t_id; last;
                    }
                }
            }

            if ($run_task_uuid && exists $inventory{$run_task_uuid}{$d_name} && $inventory{$run_task_uuid}{$d_name}{found} == 0) {
                my $stop_ts = $run->{metadata}->{measure_stop_ts};
                my $date_gmt11 = "N/A";
                if ($stop_ts) { $date_gmt11 = strftime("%Y-%m-%d %H:%M:%S", gmtime(($stop_ts / 1000) + (11 * 3600))); }
                
                $inventory{$run_task_uuid}{$d_name}{date}   = $date_gmt11;
                $inventory{$run_task_uuid}{$d_name}{status} = $run->{status} // $run->{metadata}->{run_label} // "N/A";
                $inventory{$run_task_uuid}{$d_name}{found}  = 1;
                $inventory{$run_task_uuid}{$d_name}{uuid} = $run->{metadata}->{measure_run_id} // $run->{uuid} // $run->{id} // $run->{metadata}->{uuid} // "";
            }
        }
    }
    print " OK\n";
} else {
    print " ⚠️ Échec (HTTP " . $res->code . "). L'API a refusé la requête globale. Raison : " . $res->status_line . "\n";
}

# --- 5. DIAGNOSTIC DU DERNIER RUN SI ERREUR ---
print "[5/5] Recherche des étapes bloquantes sur les échecs (Requêtes ciblées)... ";

foreach my $task_uuid (keys %inventory) {
    foreach my $d_name (keys %{$inventory{$task_uuid}}) {
        my $item = $inventory{$task_uuid}{$d_name};
        
        if ($item->{found} == 1 && lc($item->{status}) eq 'failure') {
            print "."; $| = 1; 
            my $run_uuid = $item->{uuid};
            
            if ($run_uuid ne "") {
                my $detail_res = $ua->get("$api_base/metrics/results/$run_uuid?begin=$begin_time&end=$end_time&authentication_token=$token");
                
                if ($detail_res->is_success && $detail_res->code != 204) {
                    my $detail = eval { decode_json($detail_res->decoded_content) };
                    
                    if ($detail) {
                        $detail = $detail->{results}[0] if ref($detail) eq 'HASH' && $detail->{results} && ref($detail->{results}) eq 'ARRAY';
                        $detail = $detail->{data}[0]    if ref($detail) eq 'HASH' && $detail->{data} && ref($detail->{data}) eq 'ARRAY';
                        $detail = $detail->[0]          if ref($detail) eq 'ARRAY';

                        my $failed_step;
                        if ($detail->{scenario} && $detail->{scenario}->{path}) { $failed_step = find_deepest_error($detail->{scenario}->{path}); }
                        if (!$failed_step && $detail->{metadata}) { $failed_step = $detail->{metadata}->{error_step_name} || $detail->{metadata}->{failed_step} || $detail->{metadata}->{error_step}; }
                        if (!$failed_step && $detail->{steps} && ref($detail->{steps}) eq 'ARRAY') {
                            foreach my $step (@{$detail->{steps}}) {
                                if (lc($step->{status}) ne 'success' && lc($step->{status}) ne 'ok') { $failed_step = $step->{name}; last; }
                            }
                        }
                        $item->{step} = $failed_step // "Erreur non localisée dans le JSON";
                    } else { $item->{step} = "Format JSON invalide"; }
                } else { $item->{step} = "Détail introuvable (HTTP " . $detail_res->code . ")"; }
            } else { $item->{step} = "UUID impossible à extraire"; }
        }
    }
}
print " OK\n\n";

# --- AFFICHAGE FINAL MATERIEL ---
print "\n" . "=" x 80 . "\n";
printf "%-50s | %-25s\n", "ROBOT", "CONNEXION";
print "=" x 80 . "\n";
foreach my $r_id (sort { $hw_robots{$a}->{name} cmp $hw_robots{$b}->{name} } keys %hw_robots) {
    printf "%-50s | %-25s\n", substr($hw_robots{$r_id}->{name}, 0, 49), substr($hw_robots{$r_id}->{status}, 0, 24);
}

print "\n" . "=" x 80 . "\n";
printf "%-50s | %-25s\n", "DEVICE", "ADB STATUT";
print "=" x 80 . "\n";
foreach my $d_name (sort keys %hw_devices) {
    printf "%-50s | %-25s\n", substr($d_name, 0, 49), substr($hw_devices{$d_name}, 0, 24);
}
print "\n";


# --- AFFICHAGE FINAL SCENARIOS ---
my $total_scenarios = 0;
my $count_success   = 0;
my $count_failure   = 0;
my $count_other     = 0;

print "=" x 170 . "\n";
printf "%-55s | %-15s | %-12s | %-20s | %-55s\n", "SCENARIO", "DEVICE", "STATUT", "DATE (GMT+11)", "ÉTAPE EN ERREUR";
print "=" x 170 . "\n";

foreach my $task_uuid (keys %inventory) {
    foreach my $d_name (sort keys %{$inventory{$task_uuid}}) {
        my $item = $inventory{$task_uuid}{$d_name};
        
        $total_scenarios++;
        if (lc($item->{status}) eq 'success' || lc($item->{status}) eq 'ok') { $count_success++; } 
        elsif (lc($item->{status}) eq 'failure') { $count_failure++; } 
        else { $count_other++; }

        printf "%-55s | %-15s | %-12s | %-20s | %-55s\n", 
               substr($item->{scenario}, 0, 54), substr($item->{device}, 0, 14), 
               substr($item->{status}, 0, 11), $item->{date}, substr($item->{step}, 0, 54);
    }
}

print "-" x 170 . "\n";
print "📊 RÉSUMÉ GLOBAL :\n";
print "   - Total Scénarios configurés : $total_scenarios\n";
print "   - ✅ Success                 : $count_success\n";
print "   - ❌ Failure                 : $count_failure\n";
print "   - ⚠️ Autres                  : $count_other\n";
print "=" x 170 . "\n";

# Arrêt instantané du thread
$heartbeat_active = 0;
$heartbeat_thread->join;
$ua->delete("$api_base/sessions?authentication_token=$token");

print "✅ Terminé.\n";
