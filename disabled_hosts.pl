#########################################################################################################################################
# Script disabled_hosts.pl fait par LDINH le 31 juillet 2025.										#
# Identifier les hôtes désactivés dans Centreon.											#
# Vérifier si leur dernier check remonte à plus de 6 mois.										#		
# Afficher ces hôtes dans un tableau bien formaté.											#
# Proposer à l’utilisateur de supprimer définitivement ces hôtes.									#
# Logger chaque suppression dans le fichier /var/log/centreon/disabled_hosts_deleted.log                                                #
#########################################################################################################################################







#!/usr/bin/perl
# Active le mode strict pour éviter les erreurs de syntaxe
use strict;
# Active les avertissements pour détecter les problèmes potentiels
use warnings;
# Importe le module DBI pour la connexion aux bases de données MySQL
use DBI;
# Importe la fonction strftime pour formater les dates
use POSIX qw(strftime);

# Connexion à la base Centreon
# Définition de l'hôte de la base de données (ici localhost)
my $host = "localhost";
# Nom d'utilisateur pour la connexion à la base de données
my $user = "centreon";
# Mot de passe pour la connexion à la base de données
my $password = "LyykJlmaW2EMJu5PudPBOaKv";

# Connexion à la base 'centreon' pour récupérer les informations des hôtes
my $dbh_cfg = DBI->connect("DBI:mysql:database=centreon;host=$host", $user, $password, {
    RaiseError => 1,
    PrintError => 0,
    mysql_enable_utf8 => 1,
}) or die "Erreur connexion centreon : $DBI::errstr";

# Connexion à la base 'centreon_storage' pour récupérer les dates de dernier check
my $dbh_data = DBI->connect("DBI:mysql:database=centreon_storage;host=$host", $user, $password, {
    RaiseError => 1,
    PrintError => 0,
    mysql_enable_utf8 => 1,
}) or die "Erreur connexion centreon_storage : $DBI::errstr";

my $sql_cfg = q{
# Requête SQL pour récupérer les hôtes désactivés
SELECT host_id, host_name, host_alias, host_address
FROM host
WHERE host_activate = '0'
};

my $sth_cfg = $dbh_cfg->prepare($sql_cfg);
$sth_cfg->execute();

print "Hôtes désactivés depuis plus de 6 mois :\n";
print "-------------------------------------------------------------------------------\n";

# Tableau pour stocker les IDs des hôtes à supprimer
my @host_ids;
# Tableau pour stocker les noms des hôtes supprimés
my @deleted_host_names;
# Tableau pour stocker les noms des hôtes affichés
my @host_names;

# Affichage de l'en-tête du tableau avec les colonnes formatées
printf "%-30s %-6s %-10s %-30s %-30s\n", "Nom", "ID", "État", "Alias", "Dernier check";
print "-" x 130 . "\n";

# Boucle sur chaque hôte désactivé récupéré depuis la base 'centreon'
while (my $row = $sth_cfg->fetchrow_hashref) {
    my $host_id = $row->{host_id};

    my $sql_data = q{
# Requête SQL pour récupérer la date du dernier check depuis 'centreon_storage'
        SELECT last_check
        FROM hosts
        WHERE host_id = ?
    };

    my $sth_data = $dbh_data->prepare($sql_data);
    $sth_data->execute($host_id);
    my ($last_check) = $sth_data->fetchrow_array;

# Vérifie si le dernier check est plus vieux que 6 mois
    if (defined $last_check && $last_check < time() - (6 * 30 * 24 * 60 * 60)) {
        my $last_check_date = scalar localtime($last_check);
# Tronque l'alias si sa longueur dépasse 25 caractères
        my $alias = length($row->{host_alias}) > 25 ? substr($row->{host_alias}, 0, 22) . "..." : $row->{host_alias};
# Affichage de l'en-tête du tableau avec les colonnes formatées
        printf "%-30s %-6s %-10s %-30s %-30s\n",
            $row->{host_name},
            $host_id,
            "désactivé",
            $alias,
            $last_check_date;
# Ajoute l'ID de l'hôte à la liste des hôtes à supprimer
        push @host_ids, $host_id;
# Ajoute le nom de l'hôte à la liste des noms affichés
        push @host_names, $row->{host_name};
    }
    $sth_data->finish;
}

$sth_cfg->finish;
$dbh_cfg->disconnect;
$dbh_data->disconnect;

# Si des hôtes sont à supprimer, affiche la commande SQL correspondante
if (@host_ids) {
    print "\nLa ligne de commande nécessaire à la suppression des hôtes désactivés et dont le dernier check est plus vieux que 6 mois est la suivante :\n";
# Affiche la commande SQL de suppression des hôtes
    print "DELETE FROM host WHERE host_id IN (" . join(", ", @host_ids) . ");\n";
    print "\nVoulez-vous exécuter la commande maintenant ? (o/n) : ";
# Demande à l'utilisateur s'il souhaite exécuter la suppression
    my $response = <STDIN>;
    chomp($response);
# Si l'utilisateur confirme, exécute la suppression et logue les résultats
    if ($response eq "o") {
        my $logfile = "/var/log/centreon/disabled_hosts_deleted.log";
# Ouvre le fichier de log en mode ajout (créé s'il n'existe pas)
        open(my $logfh, ">>", $logfile) or die "Impossible d'ouvrir le fichier de log : $!";
        my $date = strftime "%Y-%m-%d %H:%M:%S", localtime;
# Boucle sur chaque hôte à supprimer
        foreach my $i (0..$#host_ids) {
# Prépare la requête SQL de suppression pour chaque hôte
            my $delete_sql = "DELETE FROM host WHERE host_id = ?";
# Connexion à la base 'centreon' pour récupérer les informations des hôtes
            my $dbh_del = DBI->connect("DBI:mysql:database=centreon;host=$host", $user, $password);
            my $sth_del = $dbh_del->prepare($delete_sql);
            $sth_del->execute($host_ids[$i]);
# Écrit dans le fichier de log le nom, l'ID et la date de suppression
            print $logfh "$host_names[$i], ID: $host_ids[$i], Supprimé le: $date\n";
            $sth_del->finish;
            $dbh_del->disconnect;
        }
        close($logfh);
    my $host_list = join(", ", @deleted_host_names);
# Affiche les noms des hôtes supprimés et le fichier de log utilisé
    print "Tous les hôtes $host_list ont été supprimés, le fichier de log est disabled_hosts_deleted.log.\n";
    } else {
# Si l'utilisateur refuse, affiche que la commande n'a pas été exécutée
        print "\nLigne de commande non exécutée.\n";
    }
} else {
# Si aucun hôte ne correspond au critère, affiche un message
    print "\nAucun hôte à supprimer.\n";
}
