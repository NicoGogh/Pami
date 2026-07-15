#!/usr/bin/perl
use strict;
use warnings;
use DBI;

# Paramètres de connexion
my $db   = "centreon";
my $host = "192.168.87.185";       # IP ou hostname de ta VM
my $port = 3306;
my $user = "mariadb";            # ou un utilisateur dédié
my $pass = "cOLd-green_OraNge";      # remplace par ton mot de passe

# Connexion à la base
my $dsn = "DBI:mysql:database=$db;host=$host;port=$port";
my $dbh = DBI->connect($dsn, $user, $pass, { RaiseError => 1, PrintError => 0 });

# Requête
my $sql = q{SELECT * FROM centreon.host WHERE host_name LIKE "test_replication";};
my $sth = $dbh->prepare($sql);
$sth->execute();

# Affichage des résultats
while (my @row = $sth->fetchrow_array) {
    print join("\t", @row), "\n";
}

# Nettoyage
$sth->finish;
$dbh->disconnect;
