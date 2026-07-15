#!/usr/bin/perl

###############################################################################
# Script : check_witbe_scenario_device_robot.pl
# Auteur : Loïc Dinh Van Sang
# Date de création : 2025-09-30
# Version : 1.0
#
# Description :
# Ce script interroge l'API Witbe pour superviser l'état de santé des scénarios,
# des robots et des devices associés. Il lit un fichier CSV contenant les couples
# Centreon_host et UUID_scenario, puis soumet les résultats passivement à Centreon.
#
# Options disponibles :
#   --scenario_config_path=PATH   Chemin vers le fichier CSV de configuration des scénarios.
#   --verbose                     Active l'affichage détaillé pour le débogage.
#   --help                        Affiche ce message d'aide.
#
# Fonctionnement :
#   - Authentifie l'utilisateur auprès de l'API Witbe
#   - Envoie des heartbeats pour maintenir la session active
#   - Pour chaque scénario du fichier CSV :
#       - Récupère les détails du scénario et ses instances
#       - Évalue l'état du scénario, du robot et du device
#       - Soumet les résultats à Centreon via centengine.cmd
###############################################################################


use strict;
use warnings;
use LWP::UserAgent;
use JSON;
use POSIX qw(strftime);
use Time::Piece;
use threads;
use threads::shared;
use Getopt::Long;

# Configuration pour se connecter à l'API WITBE
my $proxy_url     = "http://srv-proxy.intranet.opt:3128";
my $api_base      = "https://opt-nc.cloud.witbe.net/api/v1";
my $username      = 'api@witbe.net';
my $password      = "apiwitbe";

# Valeur par défaut des options
my $scenario_uuid_centreon_host_path = '/usr/lib/centreon/plugins/optnc/witbe/scenario_config.csv';
my $verbose = 0;
my $help = 0;

# Parsing des options
GetOptions(
    'scenario_config_path=s' => \$scenario_uuid_centreon_host_path,
    'verbose' => \$verbose,
    'help'    => \$help,
);

# --help
if ($help) {
    print <<"END_HELP";
Usage: check_witbe_scenario_device_robot.pl [options]

Options:
  --scenario_config_path=PATH   Chemin vers le fichier CSV contenant les couples Centreon_host, UUID_scenario.
                                Exemple : /usr/lib/centreon/plugins/optnc/witbe/scenario_config_part1.csv

  --verbose                     Active l'affichage détaillé (DEBUG) pour chaque étape du script.

  --help                        Affiche ce message d'aide.

Fonctionnement :
Ce script interroge l'API Witbe pour chaque UUID de scénario listé dans le fichier CSV.
Il récupère les informations d'exécution (status, last_run), ainsi que l'état du robot et du device associés.
Il soumet ensuite les résultats passivement à Centreon via le fichier centengine.cmd.

END_HELP
    exit 0;
}

# Configuration de l'hote principal centreon qui porte les services passifs relatifs à la santé des devices et robots
my $centreon_health_host = "WITBE-HEALTH";

# Criticité selon last_run
my $delta_last_run_warning = int(20);
my $delta_last_run_critical = int(40);


eval {  #### début éval


##### Connexion à l'API WITBE

# Création de l'agent utilisateur
my $ua = LWP::UserAgent->new;
$ua->proxy(['http', 'https'], $proxy_url);
$ua->ssl_opts( verify_hostname => 0, SSL_verify_mode => 0x00 );

# Authentification
my $auth_response = $ua->post(
"$api_base/sessions",
'Content-Type' => 'application/json',
Content        => encode_json({
    username => $username,
    password => $password
    })
    );
    die "Erreur d'authentification : " . $auth_response->status_line
    unless $auth_response->is_success;

    my $auth_data = decode_json($auth_response->decoded_content);
    my $token     = $auth_data->{authentication_token};

    my $heartbeat_active :shared = 1;

    my $heartbeat_thread = threads->create(sub {
        while ($heartbeat_active) {
            my $hb_response = $ua->post("$api_base/heartbeats?authentication_token=$token");
            if ($hb_response->is_success) {
                print "Heartbeat OK : " . $hb_response->status_line . "\n" if ($verbose);
                print "Réponse API : " . $hb_response->decoded_content . "\n" if ($verbose);
                } else {
                    warn "Échec du heartbeat : " . $hb_response->status_line . "\n";
                }
                sleep(30);
            }
            });

            open my $fh, '<', $scenario_uuid_centreon_host_path
            or die "❌ Impossible d’ouvrir $scenario_uuid_centreon_host_path : $!\n";

            my $line_counter = 0;
            while (my $line = <$fh>) {
                $line_counter++;
                print "[DEBUG] Début traitement ligne $line_counter\n" if ($verbose);
                chomp $line;
                my ($centreon_host, $scenario_uuid) = split /,/, $line;

                # Récupération des détails du scénario
                my $scenario_response = $ua->get(
                "$api_base/tasks/$scenario_uuid?authentication_token=$token"
                );
                die "Erreur lors de la récupération du scénario : " . $scenario_response->status_line
                unless $scenario_response->is_success;

                my $scenario_data = decode_json($scenario_response->decoded_content);
                my $scenario_name = $scenario_data->{name} // "(non défini)";

                # Récupération des instances du scénario
                my $instances_response = $ua->get(
                "$api_base/tasks/$scenario_uuid/instances?authentication_token=$token"
                );
                die "Erreur lors de la récupération des instances : " . $instances_response->status_line
                unless $instances_response->is_success;

                my $instances_data = decode_json($instances_response->decoded_content);
                print "[DEBUG] Nombre d'instances pour $scenario_uuid : " . scalar(@{$instances_data->{instances}}) . "\n" if ($verbose);

                unless (ref($instances_data->{instances}) eq 'ARRAY') {
                    die "La réponse ne contient pas un tableau 'instances'.\n";
                    print "[DEBUG] Fin traitement ligne $line_counter\n" if ($verbose);
                }

                foreach my $instance (@{$instances_data->{instances}}) {
                    my $device_name    = $instance->{device}->{name} // "(non défini)";
                    my $device_id      = $instance->{device}->{id};
                    my $instance_uuid  = $instance->{id} // "(non défini)";
                    my $instance_status = $instance->{status} // "(non défini)";
                    my $instance_last_run = $instance->{run_infos}->{last_run_date} // "";
                    my $instance_last_run_uuid = $instance->{run_infos}->{last_run_uuid} // "";
if (!$instance_last_run_uuid) {
    warn "UUID d'exécution vide pour le scénario $scenario_uuid\n";
    next;
}

# === Requête vers metrics/results pour récupérer run_label ===
my $instance_last_run_label = "(non défini)";
my $begin_time = time() * 1000 - 9000000;  # 15 minutes avant
my $end_time = time() * 1000;
my $metrics_url = "$api_base/metrics/results/$instance_last_run_uuid?begin=$begin_time&end=$end_time&authentication_token=$token";
my $metrics_response = $ua->get($metrics_url);
if ($metrics_response->is_success) {
if ($metrics_response->is_success && $metrics_response->decoded_content ne '') {
    my $metrics_data = decode_json($metrics_response->decoded_content);
    $instance_last_run_label = $metrics_data->{metadata}->{run_label} // "(non défini)";
} else {
    warn "Erreur récupération run_label : " . $metrics_response->status_line . "\n";
    warn "Contenu brut : " . $metrics_response->decoded_content . "\n" if $verbose;
}
} else {
    warn "Erreur récupération run_label : " . $metrics_response->status_line . "\n";
}
                    my $instance_failure_messages = $instance->{failure_messages} // "(non défini)";


                    #### $instance_status = "deploying";  ########simulation du statut de l'instance

                    ### Last_run au format GMT+11
                    my $instance_last_run_GMT11 = "(non défini)";
                    if ($instance_last_run ne "") {
                        eval {
                            my $tp_utc = Time::Piece->strptime($instance_last_run, "%Y-%m-%dT%H:%M:%S");
                            my $tp_gmt11 = $tp_utc + (11 * 3600);  # Ajout de 11 heures
                            $instance_last_run_GMT11 = $tp_gmt11->strftime("%Y-%m-%d %H:%M:%S");
                            };
                            if ($@) {
                                warn "Erreur de conversion GMT+11 pour $instance_last_run : $@\n";
                            }
                        }

                        # Récupération du nom du robot via robot_id
                        my $robot_id = "(non défini)";
                        my $robot_name = "(non défini)";
                        my $robot_health = "(non défini)";
                        my $robot_connection = "(non défini)";
                        my $robot_operational = "(non défini)";
                        my $robot_license = "(non défini)";
                        my $device_operational_status_name = "(non défini)";
                        my $device_operational_status_description = "(non défini)";
                        if ($device_id) {
                            my $device_details_response = $ua->get(
                            "$api_base/devices/$device_id?authentication_token=$token"
                            );
                            if ($device_details_response->is_success) {
                                my $device_details = decode_json($device_details_response->decoded_content);
                                $robot_id = $device_details->{robot_id} // $device_details->{robot_uuid};
                                $device_operational_status_name = $device_details->{status}->{operational_status}->{name};
                                $device_operational_status_description = $device_details->{status}->{operational_status}->{description} // "(non défini)";
                                if ($robot_id) {
                                    my $robot_response = $ua->get(
                                    "$api_base/robots/$robot_id?authentication_token=$token"
                                    );
                                    if ($robot_response->is_success) {
                                        my $robot_data = decode_json($robot_response->decoded_content);
                                        $robot_name = $robot_data->{name} // "(non défini)";
                                        $robot_health = $robot_data->{status}->{health}->{name} // "(non défini)";
                                        $robot_connection = $robot_data->{status}->{connection}->{name} // "(non défini)";
                                        $robot_operational = $robot_data->{status}->{operational_status}->{name} // "(non défini)";
                                        $robot_license = $robot_data->{status}->{license}->{name} // "(non défini)";
                                    }
                                }
                            }
                        }

                        # Évaluation de l'état Centreon du scenario
                        my $centreon_status = "OK";
                        my $now = time();
                        my $now_str = strftime("%Y-%m-%dT%H:%M:%S", gmtime($now));
                        print "Date actuelle UTC : $now_str\n" if ($verbose);

                        if (!defined($instance_last_run) || $instance_last_run eq "" || !defined($instance_last_run_label) || $instance_last_run_label eq "" || $instance_last_run_label ne "Success") {
                            $centreon_status = "CRITICAL";
                            print "Instance_Last_Run est vide ou non défini.\n" if ($verbose);
                            } else {
                                my $last_run_epoch;
                                eval {
                                    my $tp = Time::Piece->strptime($instance_last_run, "%Y-%m-%dT%H:%M:%S");
                                    $last_run_epoch = $tp->epoch;
                                    };
                                    if ($@ || !defined($last_run_epoch)) {
                                        $centreon_status = "CRITICAL";
                                        print "Erreur de parsing de la date Instance_Last_Run.\n" if ($verbose);
                                        } else {
                                            my $delta_minutes = int(($now - $last_run_epoch) / 60);
                                            print "Instance_Last_Run UTC : $instance_last_run\n" if ($verbose);
                                            print "Différence en minutes : $delta_minutes\n" if ($verbose);

                                            if ($delta_minutes > $delta_last_run_critical) {
                                                $centreon_status = "CRITICAL";
                                                } elsif ($delta_minutes > $delta_last_run_warning) {
                                                    $centreon_status = "WARNING";
                                                    } elsif ($instance_status =~ /^(deploying|pending|cancelled)$/) {
                                                        $centreon_status = "WARNING";
                                                        } elsif ($instance_status =~ /^(succeeded|running)$/) {
                                                            $centreon_status = "OK";
                                                            } else {
                                                                $centreon_status = "CRITICAL";
                                                            }


                                                        }
                                                    }

                                                    # Evaluation de l'état Centreon du Robot et du Device

                                                    my $centreon_robot_status  = "OK";
                                                    my $centreon_device_status = "OK";

                                                    if ($robot_name eq "OPT-WitboxNet-X102" and $robot_connection eq "Available" and $robot_operational eq "Active") {
                                                        $centreon_robot_status = "OK";
                                                    }
                                                    elsif ($robot_name eq "OPT-WitboxNet-X102" and ($robot_connection ne "Available" or $robot_operational ne "Active")) {
                                                        $centreon_robot_status = "CRITICAL";
                                                    }
                                                    elsif ($robot_name eq "OPT-WitboxPlus-X101" and $robot_connection eq "Available" and $robot_operational eq "Active") {
                                                        $centreon_robot_status = "OK";
                                                    }
                                                    elsif ($robot_name eq "OPT-WitboxPlus-X101" and ($robot_connection ne "Available" or $robot_operational ne "Active")) {
                                                        $centreon_robot_status = "CRITICAL";
                                                    }

                                                    if ($device_name eq "Apple-iPhone-SE-2022" and $device_operational_status_name eq "Active") {
                                                        $centreon_device_status = "OK";
                                                    }
                                                    elsif ($device_name eq "Apple-iPhone-SE-2022" and $device_operational_status_name ne "Active") {
                                                        $centreon_device_status = "CRITICAL";
                                                    }
                                                    elsif ($device_name eq "Samsung-A55" and $device_operational_status_name eq "Active") {
                                                        $centreon_device_status = "OK";
                                                    }
                                                    elsif ($device_name eq "Samsung-A55" and $device_operational_status_name ne "Active") {
                                                        $centreon_device_status = "CRITICAL";
                                                    }
                                                    elsif ($device_name eq "Chrome-X102" and $device_operational_status_name eq "Active") {
                                                        $centreon_device_status = "OK";
                                                    }
                                                    elsif ($device_name eq "Chrome-X102" and $device_operational_status_name ne "Active") {
                                                        $centreon_device_status = "CRITICAL";
                                                    }


                                                    # Affichage regroupé
                                                    printf "%-36s : %s\n", "Instance_Failure_Messages", $instance_failure_messages if ($verbose);
                                                    printf "%-36s : %s\n", "Scenario_Name", $scenario_name if ($verbose);
                                                    printf "%-36s : %s\n", "Scenario_UUID", $scenario_uuid if ($verbose);
                                                    printf "%-36s : %s\n", "Instance_UUID", $instance_uuid if ($verbose);
                                                    printf "%-36s : %s\n", "Instance_Status", $instance_status if ($verbose);
                                                    printf "%-36s : %s\n", "Instance_Last_Run", $instance_last_run if ($verbose);
                                                    printf "%-36s : %s\n", "Instance_Last_Run GMT+11", $instance_last_run_GMT11 if ($verbose);
                                                    printf "%-36s : %s\n", "Instance_Last_Run_UUID", $instance_last_run_uuid if ($verbose);
                                                    printf "%-36s : %s\n", "Instance_Last_Run_Label", $instance_last_run_label if ($verbose);
                                                    printf "%-36s : %s\n", "Device_Name", $device_name if ($verbose);
                                                    printf "%-36s : %s\n", "Device_ID", $device_id if ($verbose);
                                                    printf "%-36s : %s\n", "Device_Operational_Status", $device_operational_status_name if ($verbose);
                                                    printf "%-36s : %s\n", "Device_Operational_Description", $device_operational_status_description if ($verbose);
                                                    printf "%-36s : %s\n", "Robot_Name", $robot_name if ($verbose);
                                                    printf "%-36s : %s\n", "Robot_ID", $robot_id if ($verbose);
                                                    printf "%-36s : %s\n", "Robot_Health", $robot_health if ($verbose);
                                                    printf "%-36s : %s\n", "Robot_Connection", $robot_connection if ($verbose);
                                                    printf "%-36s : %s\n", "Robot_Operational", $robot_operational if ($verbose);
                                                    printf "%-36s : %s\n", "Robot_Licence", $robot_license if ($verbose);
                                                    printf "%-36s : %s\n", "Etat Centreon Scenario", $centreon_status if ($verbose);
                                                    printf "%-36s : %s\n", "Etat Centreon Robot", $centreon_robot_status if ($verbose);
                                                    printf "%-36s : %s\n", "Etat Centreon Device", $centreon_device_status if ($verbose);
                                                    print "--------------------------------------------------\n" if ($verbose);


                                                    # === Soumission passive à Centreon ===
                                                    my $CMD_FILE = "/var/lib/centreon-engine/rw/centengine.cmd";
                                                    my $timestamp = time();

                                                    my %status_map = (
                                                    'OK'       => 0,
                                                    'WARNING'  => 1,
                                                    'CRITICAL' => 2,
                                                    'UNKNOWN'  => 3,
                                                    );

                                                    my $mapped_status = $status_map{$centreon_status} // 3;
                                                    my $mapped_status2 = $status_map{$centreon_robot_status} // 3;
                                                    my $mapped_status3 = $status_map{$centreon_device_status} // 3;

                                                    my $output_message =
						    "Last_Run_Status: $instance_last_run_label | " .
                                                    "Last_Instance_Status: $instance_status | " .
                                                    "Last run: $instance_last_run_GMT11 | " .
						    # "UUID_scenario: $scenario_uuid | " .
                                                    "Device: $device_name | " .
						    #"UUID_Device: $device_id | " .
						    #"Device_Operational_Status: $device_operational_status_name | " .
						    #"Device_Operational_Status_Description: $device_operational_status_description | " .
                                                    "Robot: $robot_name | ";
						    #"UUID_Robot: $robot_id | " .
						    #"Robot_Health: $robot_health | " .
						    #"Robot_Connection: $robot_connection | " .
						    #"Robot_Operational: $robot_operational | " .
						    #"Robot_Licence: $robot_license | " .
						    #"Instance_Failure_Messages: $instance_failure_messages |";

                                                    my $output_message2 =
                                                    "Robot_Connection: $robot_connection | " .
                                                    "Operational_Status: $robot_operational | ";

                                                    my $output_message3 =
                                                    "Operational_Status: $device_operational_status_name | ";

                                                    my $cmd_line = sprintf(
                                                    "[%d] PROCESS_SERVICE_CHECK_RESULT;%s;%s;%d;%s\n",
                                                    $timestamp, $centreon_host, $scenario_name, $mapped_status, $output_message
                                                    );
													
                                                    my $cmd_line2 = sprintf(
                                                    "[%d] PROCESS_SERVICE_CHECK_RESULT;%s;%s;%d;%s\n",
                                                    $timestamp, $centreon_health_host, $robot_name, $mapped_status2, $output_message2
                                                    );
													
                                                    my $cmd_line3 = sprintf(
                                                    "[%d] PROCESS_SERVICE_CHECK_RESULT;%s;%s;%d;%s\n",
                                                    $timestamp, $centreon_health_host, $device_name, $mapped_status3, $output_message3
                                                    );
													

                                                    print "[DEBUG] Ligne passive à injecter pour le scénario: $cmd_line" if ($verbose);
                                                    print "[DEBUG] Ligne passive à injecter pour le robot: $cmd_line2" if ($verbose);
                                                    print "[DEBUG] Ligne passive à injecter pour le device: $cmd_line3" if ($verbose);
													

                                                    if (-w $CMD_FILE) {
                                                        open my $fh, '>>', $CMD_FILE or warn "❌ Impossible d’ouvrir $CMD_FILE : $!\n";
                                                        if ($fh) {
                                                            syswrite($fh, $cmd_line);
                                                            my $bytes_written = syswrite($fh, $cmd_line);
                                                            if (defined $bytes_written) {
                                                                print "✅ Ligne injectée ($bytes_written octets) pour $scenario_name\n" if ($verbose);
                                                                } else {
                                                                    warn "❌ Échec de l’écriture dans $CMD_FILE : $!\n";
                                                                    open my $log_fh, '>>', '/var/log/centreon_injection_errors.log';
                                                                    print $log_fh "[$timestamp] Échec injection : $cmd_line";
                                                                    close $log_fh;
                                                                }
                                                            syswrite($fh, $cmd_line2);
                                                            my $bytes_written_robot = syswrite($fh, $cmd_line2);
                                                            if (defined $bytes_written_robot) {
                                                                print "✅ Ligne injectée ($bytes_written_robot octets) pour $robot_name\n" if ($verbose);
                                                                } else {
                                                                    warn "❌ Échec de l’écriture robot dans $CMD_FILE : $!\n";
                                                                    open my $log_fh_robot, '>>', '/var/log/centreon_injection_errors.log';
                                                                    print $log_fh_robot "[$timestamp] Échec injection robot : $cmd_line2";
                                                                    close $log_fh_robot;
                                                                }
                                                            syswrite($fh, $cmd_line3);
                                                            my $bytes_written_device = syswrite($fh, $cmd_line3);
                                                            if (defined $bytes_written_device) {
                                                                print "✅ Ligne injectée ($bytes_written_device octets) pour $device_name\n" if ($verbose);
                                                                } else {
                                                                    warn "❌ Échec de l’écriture device dans $CMD_FILE : $!\n";
                                                                    open my $log_fh_device, '>>', '/var/log/centreon_injection_errors.log';
                                                                    print $log_fh_device "[$timestamp] Échec injection device : $cmd_line3";
                                                                    close $log_fh_device;
                                                                }
        close $fh;
                                                                print "✅ Soumission passive Centreon effectuée pour $scenario_name\n" if ($verbose);
                                                            }
                                                            } else {
                                                                warn "❌ Fichier $CMD_FILE non accessible en écriture\n";
                                                            }
                                                        }
                                                    }


=begin #Désactivation de la fermeture de session
                                                    # Arrêt du heartbeat et fermeture de session
                                                    $heartbeat_active = 0;
                                                    $heartbeat_thread->join;

                                                    # Fermeture propre de la session Witbe
                                                    my $logout_response = $ua->delete("$api_base/sessions?authentication_token=$token");
                                                    if ($logout_response->is_success) {
                                                        print "Session fermée correctement : " . $logout_response->status_line . "\n" if ($verbose);
                                                        } else {
                                                            warn "Échec de la fermeture de session : " . $logout_response->status_line . "\n";
                                                        }
=cut

}; ### fin éval


if ($@) {
    print "❌ Erreur d'exécution : $@\n";
    exit 2;  # CRITICAL
} else {
    print "✅ Exécution réussie\n";
    exit 0;  # OK
}


