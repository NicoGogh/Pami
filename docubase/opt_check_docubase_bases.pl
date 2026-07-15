##################################################################################################################################################
# Script opt_check_docubase_bases.pl fait par LDINH le 15 juillet 2025.										 #
# Le script récupère la sortie de l'API https://$environment.intranet.opt/serviceweb/rest/api/factory/domain/1/base/$baseid/state".		 #		 
# $baseid correspond à diverses bases docubase dont la variable est définie dans la configuration du template du service centreon		 #
# via l'argument ARG1.																 #
# $environment correspont soit à "docubase" ou "docubase-qul" dont la variable est définie dans la configuration du template du service centreon #
# via l'argument ARG2.																 #
# La liste des bases Docubase est récupérable via l'url 											 #
# https://docubase-qul.intranet.opt/serviceweb/rest/api/factory/domain/1/base pour la qualification						 #
# https://docubase.intranet.opt/serviceweb/rest/api/factory/domain/1/base pour la production							 #
# avec le même login et mot de passe qui sont indiqués dans le script.										 #
##################################################################################################################################################

#!/usr/bin/perl

use strict;
use warnings;
use LWP::UserAgent;
use HTTP::Request;
use Getopt::Long;


# Récupération des arguments --base et --environment
my ($baseid, $environment);
GetOptions(
    "base=s"        => \$baseid,
    "environment=s" => \$environment,
);

# Vérification de la présence des arguments
if (!$baseid) {
    print "CRITICAL - Aucun identifiant de base fourni (--base)\n";
    exit 2;
}

if (!$environment) {
    print "CRITICAL - Aucun identifiant d'environnement fourni (--environment)\n";
    exit 2;
}

# Construction de l'URL
my $url = "https://$environment.intranet.opt/serviceweb/rest/api/factory/domain/1/base/$baseid/state";

# Identifiants d'authentification
my $username = 'CENTREON';
my $password;

# Affectation du mot de passe selon l'environnement
if ($environment eq "docubase-qul") {
	$password = 'TTin9V37FsI8P3yZq0nO'; #qul
} else {
	$password = 'qOU6mbY8WpHyjQtIlwek'; #prd
}

# Création de l'agent utilisateur
my $ua = LWP::UserAgent->new;
$ua->timeout(10);

# Création de la requête HTTP avec authentification
my $req = HTTP::Request->new(GET => $url);
$req->authorization_basic($username, $password);

# Envoi de la requête
my $response = $ua->request($req);

# Traitement de la réponse
if ($response->is_success) {
    my $content = $response->decoded_content;
    print "Réponse brute : $content\n";

    # Vérification simple sans parsing JSON
    if ($content =~ /"started"\s*:\s*true/) {
        print "OK - Base $baseid démarrée\n";
        exit 0;
    } else {
        print "CRITICAL - Base $baseid NON démarrée\n";
        exit 2;
    }
} else {
    print "CRITICAL - Erreur HTTP pour la base $baseid : " . $response->status_line . "\n";
    exit 2;
}

