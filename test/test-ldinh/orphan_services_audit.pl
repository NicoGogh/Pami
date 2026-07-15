#!/usr/bin/perl
use strict;
use warnings;
use DBI;
use Getopt::Long;

# Paramètres
my $dsn      = "DBI:mysql:host=localhost";
my $user     = "noc_ro";
my $password = "noc_ro";

my $db_centreon         = "centreon";
my $db_centreon_storage = "centreon_storage";

# Options
my $csv_file;
my $help;
GetOptions(
    "csv=s" => \$csv_file,
    "help"  => \$help,
);

if ($help) {
    print <<"USAGE";
Usage: $0 [options]

Options:
  --csv <fichier>   Exporter le tableau des orphelins au format CSV dans le fichier spécifié.
  --help            Affiche cette aide.

Description:
Ce script analyse les service_id présents dans centreon_storage.services mais absents de centreon.service.
Pour chaque service_id orphelin, il vérifie la présence dans les tables :
  logs, servicestateevents, log_archive_service, index_data, customvariables, centreon_acl.
Ajoute une colonne To_Clean = YES si toutes les colonnes sont NO, sinon NO.
USAGE
    exit 0;
}

# Connexion
my $dbh = DBI->connect($dsn, $user, $password, { RaiseError => 1, PrintError => 0 })
    or die "Impossible de se connecter : $DBI::errstr\n";

# 1. Charger tous les service_id de centreon_storage.services
print "Chargement des services dans centreon_storage.services...\n";
my %storage_services;
my $sth = $dbh->prepare("SELECT service_id FROM $db_centreon_storage.services");
$sth->execute();
while (my $row = $sth->fetchrow_arrayref) {
    $storage_services{$row->[0]} = 1;
}
$sth->finish();
my $count_storage = scalar(keys %storage_services);
print "Nombre de service_id dans centreon_storage.services : $count_storage\n";

# 2. Charger tous les service_id existants dans centreon.service
print "Chargement des services dans centreon.service...\n";
my %existing_services;
$sth = $dbh->prepare("SELECT service_id FROM $db_centreon.service");
$sth->execute();
while (my $row = $sth->fetchrow_arrayref) {
    $existing_services{$row->[0]} = 1;
}
$sth->finish();
my $count_centreon = scalar(keys %existing_services);
print "Nombre de service_id dans centreon.service : $count_centreon\n";

# 3. Filtrer les orphelins
my @orphans = grep { !exists $existing_services{$_} } keys %storage_services;
print "Nombre d'orphelins potentiels : " . scalar(@orphans) . "\n";

# 4. Charger les références par table
print "Chargement des références dans les tables principales...\n";
my @tables = qw(logs servicestateevents log_archive_service index_data customvariables centreon_acl);
my %table_refs;
foreach my $table (@tables) {
    print "Table : $table\n";
    my $sql = "SELECT DISTINCT service_id FROM $db_centreon_storage.$table";
    $sth = $dbh->prepare($sql);
    $sth->execute();
    while (my $row = $sth->fetchrow_arrayref) {
        $table_refs{$table}{$row->[0]} = 1;
    }
    $sth->finish();
}
$dbh->disconnect();

# 5. Préparer sortie
my $header = "service_id;" . join(";", @tables) . ";To_Clean\n";
print "\n$header";

my $csv_content = $header;
my $clean_count = 0;

foreach my $sid (@orphans) {
    my @values;
    foreach my $table (@tables) {
        push @values, (exists $table_refs{$table}{$sid} ? "YES" : "NO");
    }

    # Logique To_Clean :
    # YES si toutes les colonnes sont NO
    # NO si logs OR servicestateevents OR log_archive_service = YES
    my $to_clean = "YES";
    if ($values[0] eq "YES" || $values[1] eq "YES" || $values[2] eq "YES") {
        $to_clean = "NO";
    } else {
        # Si une autre colonne est YES, on garde NO
        if (grep { $_ eq "YES" } @values) {
            $to_clean = "NO";
        }
    }

    $clean_count++ if $to_clean eq "YES";

    my $line = $sid . ";" . join(";", @values) . ";" . $to_clean . "\n";
    print $line;
    $csv_content .= $line;
}

# 6. Export CSV si demandé
if ($csv_file) {
    open(my $fh, ">", $csv_file) or die "Impossible d'écrire dans $csv_file : $!";
    print $fh $csv_content;
    close($fh);
    print "\nFichier CSV généré : $csv_file\n";
}

print "\nNombre de services à nettoyer (To_Clean = YES) : $clean_count\n";
print "Analyse terminée.\n";
