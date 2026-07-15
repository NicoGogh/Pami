#!/usr/bin/perl
use strict;
use warnings;
use Getopt::Long;

# Variables par défaut
my $service_id;
my $service_description;
my $help;

# Gestion des options
GetOptions(
    'service_id=s'          => \$service_id,
    'service_description=s' => \$service_description,
    'help'                  => \$help
);

# Affichage de l'aide
if ($help || (!$service_id && !$service_description)) {
    print <<"USAGE";
Usage: $0 --service_id <ID> --service_description <DESCRIPTION>

Options:
  --service_id            ID du service à vérifier (ex: 265162)
  --service_description   Description du service à vérifier (ex: Mobiles-IOS_YouTube)
  --help                  Affiche cette aide

Exemple:
  $0 --service_id 265162 --service_description "Mobiles-IOS_YouTube"
USAGE
    exit;
}

# Commande mysql
my $mysql_cmd = 'mysql --batch --skip-column-names';

# Tables à vérifier pour service_id
my @tables_service_id = (
    'centreon.downtime_cache',
    'centreon.giv_components_template',
    'centreon.mod_bam_kpi',
    'centreon.mod_bam_view_kpi',
    'centreon.mod_bi_host_service_relations',
    'centreon.mod_bi_host_service_relations_V01',
    'centreon.mod_ppm_host_service_relation',
    'centreon.service',
    'centreon.traps_service_relation',
    'centreon_storage.acknowledgements',
    'centreon_storage.centreon_acl',
    'centreon_storage.comments',
    'centreon_storage.customvariables',
    'centreon_storage.downtimes',
    'centreon_storage.eventhandlers',
    'centreon_storage.flappingstatuses',
    'centreon_storage.index_data',
    'centreon_storage.issues',
    'centreon_storage.log_archive_last_status',
    'centreon_storage.log_archive_service',
    'centreon_storage.logs',
    'centreon_storage.mod_bam_reporting_kpi',
    'centreon_storage.mod_bi_servicemetrics',
    'centreon_storage.mod_bi_services',
    'centreon_storage.mod_dsm_history',
    'centreon_storage.mod_dsm_locks',
    'centreon_storage.notifications',
    'centreon_storage.services',
    'centreon_storage.services_servicegroups',
    'centreon_storage.services_services_dependencies',
    'centreon_storage.servicestateevents'
);

# Tables à vérifier pour service_description
my @tables_service_desc = (
    'centreon.service',
    'centreon_storage.index_data',
    'centreon_storage.log_archive_last_status',
    'centreon_storage.logs',
    'centreon_storage.mod_bam_reporting',
    'centreon_storage.mod_bam_reporting_kpi',
    'centreon_storage.mod_bam_reporting_status',
    'centreon_storage.mod_bi_servicemetrics',
    'centreon_storage.mod_bi_services'
);

# Listes pour stocker les tables qui matchent
my @matched_id;
my @matched_desc;

# Vérification par service_id
if ($service_id) {
    print "=== Vérification par service_id ($service_id) ===\n";
    foreach my $table (@tables_service_id) {
        my $query = qq{SELECT COUNT(*) FROM $table WHERE service_id = '$service_id';};
        my $count = `$mysql_cmd -e "$query"`;
        chomp($count);
        printf "%-50s %s\n", $table, $count;
        push @matched_id, $table if $count > 0;
    }
}

# Vérification par service_description
if ($service_description) {
    print "\n=== Vérification par service_description ($service_description) ===\n";
    foreach my $table (@tables_service_desc) {
        my $query = qq{SELECT COUNT(*) FROM $table WHERE service_description = '$service_description';};
        my $count = `$mysql_cmd -e "$query"`;
        chomp($count);
        printf "%-50s %s\n", $table, $count;
        push @matched_desc, $table if $count > 0;
    }
}

# Résumé
print "\n=== Résumé ===\n";
if ($service_id) {
    print "Tables avec service_id ($service_id) trouvé :\n";
    print @matched_id ? join("\n", @matched_id) . "\n" : "Aucune table trouvée.\n";
}
if ($service_description) {
    print "\nTables avec service_description ($service_description) trouvé :\n";
    print @matched_desc ? join("\n", @matched_desc) . "\n" : "Aucune table trouvée.\n";
}
