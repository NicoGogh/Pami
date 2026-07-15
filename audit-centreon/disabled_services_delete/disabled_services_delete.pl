#########################################################################################################################################
# Script disabled_services_delete.pl fait par LDINH le 22 aout 2025.                                                                    #
# Supprime les services centreon desactives dont le dernier check est plus vieux que X jours.                                           #
# Le script fait un dump de la base centreon avant suppression des services.                                                            #
#########################################################################################################################################



#!/usr/bin/perl
use strict;
use warnings;
use DBI;
use POSIX qw(strftime);

# Variables de connexion à la base Centreon (à modifier si besoin)
my $db_user = 'centreon';
my $db_pass = 'LyykJlmaW2EMJu5PudPBOaKv';
my $db_host = 'localhost';
my $db_name = 'centreon';

# nombre de jours modifiables depuis le dernier check du service
my $days_threshold = 180; 


# Dossier de sortie pour le CSV et le log
my $output_dir = "/usr/lib/centreon/plugins/optnc/audit-centreon/disabled_services_delete";       # Dossier pour le CSV
my $log_dir    = "/var/log/centreon/audit";  # Dossier pour le log
my $dump_dir   = "/var/cache/centreon/backup"; #Dossier pour le dump de la base centreon

# Génération de l'horodatage compact : YYYYMMDD_HHMMSS
my $timestamp = strftime("%Y%m%d_%H%M%S", localtime);
my $csv_file = "$output_dir/${timestamp}-disabled_services.csv";
my $log_file = "$log_dir/${timestamp}-disabled_service_deleted.log";

# Connexion à la base de données Centreon
my $dbh = DBI->connect("DBI:mysql:$db_name;host=$db_host", $db_user, $db_pass, { RaiseError => 1, mysql_enable_utf8 => 1 });

# Requête SQL pour récupérer les services désactivés
my $sql = qq{
    SELECT 
        h.host_name, 
        h.host_id,
        s.service_description, 
        s.service_id,
        s.service_activate,
        cs.last_check
    FROM 
        centreon.service s
    JOIN 
        centreon.host_service_relation hsr ON s.service_id = hsr.service_service_id
    JOIN 
        centreon.host h ON hsr.host_host_id = h.host_id
    JOIN 
        centreon_storage.services cs ON s.service_id = cs.service_id
    WHERE 
        s.service_activate = '0'
        AND s.service_register = '1'
        AND cs.last_check < UNIX_TIMESTAMP(NOW() - INTERVAL $days_threshold DAY)
};

my $sth = $dbh->prepare($sql);
$sth->execute();

# Récupération des données
my @rows;
my $has_services = 0;
while (my @row = $sth->fetchrow_array) {
    my ($host_name, $host_id, $service_description, $service_id, $service_activate, $last_check) = @row;
    my $last_check_date = strftime("%Y-%m-%d %H:%M:%S", localtime($last_check));
    my $days_since_check = int((time() - $last_check) / 86400);
    push @rows, [$host_name, $host_id, $service_description, $service_id, $service_activate, $last_check_date, $days_since_check];
$has_services = 1;
}

unless ($has_services) {
    print "Il n'y a aucun service désactivé dont le dernier check est plus vieux que $days_threshold jours.\n";
    exit;
}

my $dump_file = "$dump_dir/centreon-${timestamp}.sql";
my $dump_cmd = "mysqldump -u$db_user -p$db_pass -h$db_host $db_name > $dump_file";
system($dump_cmd) == 0 or die "Échec du dump de la base Centreon : $!";
# Tri par host_name puis service_description
@rows = sort {
    lc($a->[0]) cmp lc($b->[0]) || lc($a->[2]) cmp lc($b->[2])
} @rows;

# Écriture du CSV
open my $csv_fh, '>:encoding(utf8)', $csv_file or die "Impossible d'ouvrir le fichier CSV : $!";
print $csv_fh "host_name,host_id,service_description,service_id,service_activate,last_check,days_since_last_check\n";
foreach my $row (@rows) {
    print $csv_fh join(',', map { s/"/""/gr =~ s/,/ /gr } @$row), "\n";
}
close $csv_fh;

# Écriture du log et suppression des services desactives
open my $log_fh, '>:encoding(utf8)', $log_file or die "Impossible d'ouvrir le fichier log : $!";

foreach my $row (@rows) {
    my ($host_name, $host_id, $service_description, $service_id, $service_activate, $last_check_date, $days_since_check) = @$row;

    my $delete_sql = "DELETE FROM centreon.service WHERE service_id = ?"; 
    my $delete_sth = $dbh->prepare($delete_sql);

    if ($delete_sth->execute($service_id)) {
        print $log_fh "[$timestamp] Suppression OK : service_id=$service_id, host_name=$host_name, service_description=$service_description\n";
    } else {
        print $log_fh "[$timestamp] ERREUR suppression : service_id=$service_id, host_name=$host_name, service_description=$service_description\n";
    }
}

close $log_fh;
$dbh->disconnect;

# Affichage des chemins complets
print "Fichier CSV $csv_file\n";
print "Fichier log $log_file\n";
print "Fichier dump $dump_file\n";
