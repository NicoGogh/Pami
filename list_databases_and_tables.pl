#!/usr/bin/perl

use strict;
use warnings;
use DBI;

# Paramètres de connexion
my $host = "localhost";
my $username = "centreon";
my $password = "LyykJlmaW2EMJu5PudPBOaKv";

# Connexion initiale sans base spécifique
my $dsn = "DBI:mysql:host=$host";
my $dbh = DBI->connect($dsn, $username, $password, {
    RaiseError => 1,
    PrintError => 0,
    mysql_enable_utf8 => 1,
}) or die "Connexion échouée : $DBI::errstr";

# Récupération des bases
my $sth_db = $dbh->prepare("SHOW DATABASES");
$sth_db->execute();

print "Bases de données disponibles :\n";
print "------------------------------\n";

while (my ($db_name) = $sth_db->fetchrow_array) {
    print "\n📁 Base : $db_name\n";

    # Connexion à chaque base
    my $dsn_db = "DBI:mysql:database=$db_name;host=$host";
    my $dbh_db = DBI->connect($dsn_db, $username, $password, {
        RaiseError => 0,
        PrintError => 0,
        mysql_enable_utf8 => 1,
    });

    if ($dbh_db) {
        my $sth_tables = $dbh_db->prepare("SHOW TABLES");
        $sth_tables->execute();

        while (my ($table_name) = $sth_tables->fetchrow_array) {
            print "   📄 Table : $table_name\n";
        }

        $sth_tables->finish;
        $dbh_db->disconnect;
    } else {
        print "   ⚠️ Impossible de se connecter à la base $db_name\n";
    }
}

$sth_db->finish;
$dbh->disconnect;

