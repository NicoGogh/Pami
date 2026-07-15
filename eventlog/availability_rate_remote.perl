#!/usr/bin/perl

###############################################################################
# Script Name : availability_rate.perl
# Description : Calcule les taux et durées de disponibilité des hôtes et
#               groupes d'hôtes dans Centreon sur une période donnée.
#
# Auteur      : Loïc Dinh Van Sang
# Version     : 1.0 (strict options)
# Date        : 2025-10-17
#
# Usage       :
#   perl availability_rate.perl --start "YYYY-MM-DD HH:MM:SS" \
#                                --end "YYYY-MM-DD HH:MM:SS" \
#                                [--hg_id <ID>] [--verbose] [--help]
#
# Options :
#   --start      Début de la période (format : YYYY-MM-DD HH:MM:SS)
#   --end        Fin de la période (format : YYYY-MM-DD HH:MM:SS)
#   --hg_id      ID du groupe d'hôtes (optionnel)
#   --verbose    Affiche les détails des calculs
#   --help       Affiche cette aide
#
# Exemple :
#   perl availability_rate.perl --start "2025-09-01 00:00:00" \
#                                --end "2025-09-30 23:59:59" \
#                                --hg_id 120 --verbose
#
# Notes :
#   - Les options non reconnues provoquent une erreur immédiate.
#   - Les fichiers CSV générés contiennent toutes les métriques calculées :
#       * Durées UP, DOWN, UNREACHABLE, MAINTENANCE
#       * Durées indéterminées (réelles et implicites)
#       * Taux par rapport à la période demandée et au temps significatif
#
###############################################################################



use strict;
use warnings;
use POSIX qw(strftime);
use Time::Piece;
use Getopt::Long;

# Options
my ($start_opt, $end_opt, $verbose, $hg_id_opt, $help);
GetOptions(
    'start=s'  => \$start_opt,
    'end=s'    => \$end_opt,
    'verbose'  => \$verbose,
    'hg_id=s'  => \$hg_id_opt,
    'help'     => \$help
);

if ($help) {
    print <<"USAGE";
Usage: $0 [options]
    --start    Début de la période (format: YYYY-MM-DD HH:MM:SS)
    --end      Fin de la période (format: YYYY-MM-DD HH:MM:SS)
    --hg_id    ID du groupe d'hôtes (optionnel)
    --verbose  Affiche les détails des calculs
    --help     Affiche cette aide

Comportement par défaut :
    Si --start et --end ne sont pas utilisées, le script calcule la disponibilité
    pour la période allant du premier jour du mois précédent à
    00:00:00 jusqu'au premier jour du mois en cours à 00:00:00.
	
    Si l'option --hg_id n'est pas utilisée, le script renvoie la disponibilité de tous
    les hôtes de tous les groupes d'hôtes.
Exemple :
    $0 --start "2025-09-01 00:00:00" --end "2025-09-30 23:59:59" --hg_id 120 --verbose

Description des colonnes CSV :
    host_id / group_id                Identifiant interne Centreon
    host_name / group_name            Nom de l'hôte ou du groupe
    duration_up                       Durée totale en UP (secondes)
    duration_down                     Durée totale en DOWN
    duration_unreachable              Durée totale en UNREACHABLE
    duration_maintenance              Durée en maintenance planifiée
    duration_undetermined_real        Durée indéterminée réelle (trous dans les données)
    duration_undetermined_implicit    Durée indéterminée implicite (période demandée non couverte)
    requested_total_time              Temps total demandé (end - start)
    rate_*_requested                  Pourcentage par rapport à la période demandée
    mean_total_time                   Temps significatif (UP + DOWN + UNREACHABLE)
    rate_*_mean                       Pourcentage par rapport au temps significatif

Calculs :
    - Période demandée = end - start (en secondes)
    - Temps significatif = UP + DOWN + UNREACHABLE
    - Les hôtes avec des durées indéterminées : si la période demandée dépasse la couverture réelle,
      on ajoute une durée implicite indéterminée.

USAGE
    exit;
}

# Calcul des valeurs par défaut dynamiques
my ($sec,$min,$hour,$mday,$mon,$year) = localtime();
$year += 1900;
$mon += 1; # Perl localtime month is 0-based


my $end_year = $year;
my $end_month = $mon;
my $end_str = sprintf("%04d-%02d-01 00:00:00", $end_year, $end_month);

my $start_year = $end_year;
my $start_month = $end_month - 1;
if ($start_month == 0) {
    $start_month = 12;
    $start_year -= 1;
}
my $start_str = sprintf("%04d-%02d-01 00:00:00", $start_year, $start_month);

# Vérification dépendance start/end
if ((defined $start_opt && !defined $end_opt) || (!defined $start_opt && defined $end_opt)) {
    die "Erreur: si vous utilisez --start, vous devez aussi fournir --end (et inversement).
";
}

# Remplacement si options fournies
$start_str = $start_opt if defined $start_opt;
$end_str   = $end_opt   if defined $end_opt;

# Validation format YYYY-MM-DD HH:MM:SS
my $date_regex = qr/^\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}$/;
unless ($start_str =~ $date_regex && $end_str =~ $date_regex) {
    die "Erreur: format de date invalide. Utilisez YYYY-MM-DD HH:MM:SS
";
}

# Conversion en timestamps UTC pour la base Centreon
my $offset = 11 * 3600; # Décalage GMT+11
my $date_start = Time::Piece->strptime($start_str, "%Y-%m-%d %H:%M:%S")->epoch - $offset;
my $date_end   = Time::Piece->strptime($end_str, "%Y-%m-%d %H:%M:%S")->epoch - $offset;

# Vérification ordre chronologique
if ($date_start >= $date_end) {
    die "Erreur: la date de début (--start) doit être antérieure à la date de fin (--end).
";
}

my $requested_period = $date_end - $date_start;

# Affichage debug si verbose
if ($verbose) {
    print "Période utilisée : $start_str -> $end_str
";
}

# Formatage des dates pour les noms de fichiers (en heure locale)
my $start_fmt = strftime("%Y_%m_%d", localtime($date_start + $offset));
my $end_fmt   = strftime("%Y_%m_%d", localtime($date_end + $offset));

# Fichiers CSV
my $host_csv  = defined $hg_id_opt ? "hosts_availability-hg$hg_id_opt-$start_fmt-$end_fmt.csv" : "hosts_availability-$start_fmt-$end_fmt.csv";
my $group_csv = defined $hg_id_opt ? "hostgroups_availability-hg$hg_id_opt-$start_fmt-$end_fmt.csv" : "hostgroups_availability-$start_fmt-$end_fmt.csv";

open(FH_HOST, '>', $host_csv) or die "Cannot open $host_csv: $!";
print FH_HOST "host_id;host_name;group_id;group_name;duration_up;duration_down;duration_unreachable;duration_maintenance;duration_undetermined_real;duration_undetermined_implicit;requested_total_time;rate_up_requested;rate_down_requested;rate_unreachable_requested;rate_maintenance_requested;rate_undetermined_requested;mean_total_time;rate_up_mean;rate_down_mean;rate_unreachable_mean
";

open(FH_GROUP, '>', $group_csv) or die "Cannot open $group_csv: $!";
print FH_GROUP "group_id;group_name;duration_up;duration_down;duration_unreachable;duration_maintenance;duration_undetermined_real;duration_undetermined_implicit;requested_total_time;rate_up_requested;rate_down_requested;rate_unreachable_requested;rate_maintenance_requested;rate_undetermined_requested;mean_total_time;rate_up_mean;rate_down_mean;rate_unreachable_mean
";

# Fonction de formatage des durées
sub format_duration {
    my ($seconds) = @_;
    my $days = int($seconds / 86400); $seconds %= 86400;
    my $hours = int($seconds / 3600); $seconds %= 3600;
    my $minutes = int($seconds / 60); $seconds %= 60;
    return sprintf("%dj %02dh %02dm %02ds", $days, $hours, $minutes, $seconds);
}

# Récupération des groupes d'hôtes
my @groups;
if (defined $hg_id_opt) {
    @groups = `mysql -h 192.168.87.185 -u mardiadb -pcOLd-green_OraNge -e "SELECT hg_id, hg_name FROM centreon.hostgroup WHERE hg_id = '$hg_id_opt';"`;
} else {
    @groups = `mysql -h 192.168.87.185 -u mardiadb -pcOLd-green_OraNge -e "SELECT hg_id, hg_name FROM centreon.hostgroup ORDER BY hg_name;"`;
}
shift @groups;

foreach my $group_line (@groups) {
    chomp $group_line;
    my ($hg_id, $hg_name) = split(/	/, $group_line);

    my $host_query = qq{
        SELECT centreon.host.host_id, centreon.host.host_name
        FROM centreon.hostgroup_relation
        JOIN centreon.host ON centreon.hostgroup_relation.host_host_id = centreon.host.host_id
        WHERE centreon.hostgroup_relation.hostgroup_hg_id = '$hg_id'
        AND centreon.host.host_activate = '1';
    };

    my @hosts = `mysql -h 192.168.87.185 -u mardiadb -pcOLd-green_OraNge -e "$host_query"`;
    shift @hosts;
    next unless @hosts;

    my ($total_up, $total_down, $total_unreachable, $total_undetermined, $total_maintenance, $total_undetermined_implicite) = (0, 0, 0, 0, 0, 0);

    foreach my $line (@hosts) {
        chomp $line;
        my ($host_id, $host_name) = split(/	/, $line);

        my $sql = qq{
            SELECT MIN(date_start), MAX(date_end),
            SUM(UPTimeScheduled), SUM(DOWNTimeScheduled), SUM(UNREACHABLETimeScheduled),
            SUM(UNDETERMINEDTimeScheduled), SUM(MaintenanceTime)
            FROM centreon_storage.log_archive_host
            WHERE host_id = $host_id
            AND date_start >= $date_start
            AND date_end <= $date_end;
        };

        my @output = `mysql -h 192.168.87.185 -u mardiadb -pcOLd-green_OraNge -e "$sql"`;
        shift @output;
        my $result = $output[0];
        chomp $result;

        my ($min_start, $max_end, $up, $down, $unreachable, $undetermined, $maintenance) = split(/	/, $result);
# Normalisation des valeurs pour éviter les NULL et warnings
$up          = ($up && $up ne 'NULL') ? $up : 0;
$down        = ($down && $down ne 'NULL') ? $down : 0;
$unreachable = ($unreachable && $unreachable ne 'NULL') ? $unreachable : 0;
$maintenance = ($maintenance && $maintenance ne 'NULL') ? $maintenance : 0;
$undetermined= ($undetermined && $undetermined ne 'NULL') ? $undetermined : 0;
$min_start   = ($min_start && $min_start ne 'NULL') ? $min_start : 0;
$max_end     = ($max_end && $max_end ne 'NULL') ? $max_end : 0;

        $up ||= 0; $down ||= 0; $unreachable ||= 0; $undetermined ||= 0; $maintenance ||= 0;

        my $significant_time = $up + $down + $unreachable;
        my $covered_time = ($min_start && $max_end) ? ($max_end - $min_start) : 0;
        my $undetermined_implicite = $requested_period - $covered_time;
        $undetermined_implicite = ($undetermined_implicite > 0) ? $undetermined_implicite : 0;
        my $undetermined_total = $undetermined + $undetermined_implicite;

        my $up_rate_requested = ($requested_period > 0) ? ($up / $requested_period) * 100 : 0;
        my $down_rate_requested = ($requested_period > 0) ? ($down / $requested_period) * 100 : 0;
        my $unreachable_rate_requested = ($requested_period > 0) ? ($unreachable / $requested_period) * 100 : 0;
        my $maintenance_rate_requested = ($requested_period > 0) ? ($maintenance / $requested_period) * 100 : 0;
        my $undetermined_rate_requested = ($requested_period > 0) ? ($undetermined_total / $requested_period) * 100 : 0;

        my $availability = $significant_time > 0 ? ($up / $significant_time) * 100 : 0;
        my $down_rate = $significant_time > 0 ? ($down / $significant_time) * 100 : 0;
        my $unreachable_rate = $significant_time > 0 ? ($unreachable / $significant_time) * 100 : 0;

        if ($verbose) {
            print "=== $host_name (ID: $host_id) ===
";
            print ">> Par rapport à la période demandée
";
            printf "UP : %.2f %% (%s)
", $up_rate_requested, format_duration($up);
            printf "DOWN : %.2f %% (%s)
", $down_rate_requested, format_duration($down);
            printf "UNREACHABLE : %.2f %% (%s)
", $unreachable_rate_requested, format_duration($unreachable);
            printf "MAINTENANCE : %.2f %% (%s)
", $maintenance_rate_requested, format_duration($maintenance);
            printf "UNDETERMINED : %.2f %% (%s)
", $undetermined_rate_requested, format_duration($undetermined_total);
            print "
>> Par rapport au temps significatif (UP + DOWN + UNREACHABLE)
";
            printf "Disponibilité (UP) : %.2f %% (%s)
", $availability, format_duration($up);
            printf "Indisponibilité DOWN : %.2f %% (%s)
", $down_rate, format_duration($down);
            printf "Indisponibilité UNREACHABLE : %.2f %% (%s)

", $unreachable_rate, format_duration($unreachable);
        }

        print FH_HOST "$host_id;$host_name;$hg_id;$hg_name;$up;$down;$unreachable;$maintenance;$undetermined;$undetermined_implicite;$requested_period;$up_rate_requested;$down_rate_requested;$unreachable_rate_requested;$maintenance_rate_requested;$undetermined_rate_requested;$significant_time;$availability;$down_rate;$unreachable_rate
";

        $total_up += $up;
        $total_down += $down;
        $total_unreachable += $unreachable;
        $total_undetermined += $undetermined;
        $total_maintenance += $maintenance;
        $total_undetermined_implicite += $undetermined_implicite;
    }

    my $group_requested_total_time = $requested_period * scalar(@hosts);
    my $group_undetermined_total = $total_undetermined + $total_undetermined_implicite;

    my $group_up_rate_requested = ($group_requested_total_time > 0) ? ($total_up / $group_requested_total_time) * 100 : 0;
    my $group_down_rate_requested = ($group_requested_total_time > 0) ? ($total_down / $group_requested_total_time) * 100 : 0;
    my $group_unreachable_rate_requested = ($group_requested_total_time > 0) ? ($total_unreachable / $group_requested_total_time) * 100 : 0;
    my $group_maintenance_rate_requested = ($group_requested_total_time > 0) ? ($total_maintenance / $group_requested_total_time) * 100 : 0;
    my $group_undetermined_rate_requested = ($group_requested_total_time > 0) ? ($group_undetermined_total / $group_requested_total_time) * 100 : 0;

    my $group_significant_time = $total_up + $total_down + $total_unreachable;
    my $group_availability = $group_significant_time > 0 ? ($total_up / $group_significant_time) * 100 : 0;
    my $group_down_rate = $group_significant_time > 0 ? ($total_down / $group_significant_time) * 100 : 0;
    my $group_unreachable_rate = $group_significant_time > 0 ? ($total_unreachable / $group_significant_time) * 100 : 0;

    if ($verbose) {
        print "=== Groupe d'hôtes : $hg_name (ID: $hg_id) ===
";
        print ">> Par rapport à la période demandée
";
        printf "UP : %.2f %% (%s)
", $group_up_rate_requested, format_duration($total_up);
        printf "DOWN : %.2f %% (%s)
", $group_down_rate_requested, format_duration($total_down);
        printf "UNREACHABLE : %.2f %% (%s)
", $group_unreachable_rate_requested, format_duration($total_unreachable);
        printf "MAINTENANCE : %.2f %% (%s)
", $group_maintenance_rate_requested, format_duration($total_maintenance);
        printf "UNDETERMINED : %.2f %% (%s)
", $group_undetermined_rate_requested, format_duration($group_undetermined_total);
        print "
>> Par rapport au temps significatif (UP + DOWN + UNREACHABLE)
";
        printf "Disponibilité (UP) : %.2f %% (%s)
", $group_availability, format_duration($total_up);
        printf "Indisponibilité DOWN : %.2f %% (%s)
", $group_down_rate, format_duration($total_down);
        printf "Indisponibilité UNREACHABLE : %.2f %% (%s)
", $group_unreachable_rate, format_duration($total_unreachable);
        print "
" . ("=" x 80) . "

";
    }

    print FH_GROUP "$hg_id;$hg_name;$total_up;$total_down;$total_unreachable;$total_maintenance;$total_undetermined;$total_undetermined_implicite;$group_requested_total_time;$group_up_rate_requested;$group_down_rate_requested;$group_unreachable_rate_requested;$group_maintenance_rate_requested;$group_undetermined_rate_requested;$group_significant_time;$group_availability;$group_down_rate;$group_unreachable_rate
";
}

close(FH_HOST);
close(FH_GROUP);
