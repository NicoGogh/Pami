#!/usr/bin/perl 
use strict;
use warnings;
use LWP::UserAgent;
use JSON ;
use HTTP::Request;

# Configuration
my $host = 'cops-test';
my $service = 'mana-cops-import';
my $api_url = 'https://sli-centreon-c1-int.intranet.opt/centreon/api/index.php';
my $token = 'UZj8CB8Eis5HGdBk6v3eVJiiBbWEyYeD/zLse0GgTF4kxekrGmfiW+HeUjJEJVN0';

#Fonction pour quitter le programme avec un code de sortie et un message
sub exitProgram {
    my ($code, $message) = @_;
    print $message."\n";
    exit $code;
}

# Créer l'agent utilisateur
my $ua = LWP::UserAgent->new;

# Construire l'URL avec les paramètres GET
my $url = "$api_url?action=list&object=centreon_realtime_services&viewType=all&sortType=name&searchHost=$host&search=$service&fields=description,host_name,state";

# Créer la requête HTTP GET
my $req = HTTP::Request->new(GET => $url);
$req->header('Accept' => 'application/json');
$req->header('centreon-auth-token' => $token);

# Envoyer la requête
my $res = $ua->request($req);

# Si on a une erreur lors de la requête
if (!$res->is_success) {
    # exit 3; # UNKNOWN
    exitProgram(3, "HTTP error: ".$res->status_line);
}


# On tente de décoder le contenu JSON de la réponse HTTP
my $data = eval { decode_json($res->decoded_content) };

# On verifie si une erreur s'est produite pendant le décodage ou si le résultat n'est pas un tableau, ou si le tableau est vide
if ($@ || ref($data) ne 'ARRAY' || !@$data) {
    # exit 3; # UNKNOWN
    exitProgram(3, "Service '$service' sur l'hôte '$host introuvable");
}

my %map = (
    0=>'OK',
    1=>'WARNING',
    2=>'CRITICAL',
    3=>'UNKNOWN'
);

# On recupère l'état du premier élément du tableau de données
my $state = $data->[0]{state};

# On vérifie si l'état est connu (existe dans la table %map)
unless (exists $map{$state}) {
    exitProgram(3, "État inconnu pour le service '$service' sur l'hôte '$host'");
}


# On traduit le code d'état en texte via la table de correspondance
my $status_text = $map{$state};
# On construit le message de sortie
my $output = "Statut du service '$service' sur l'hôte '$host' : $status_text ($state)\n";
# print "Statut du service '$service' sur l'hôte '$host' : $text ($state)\n";
exitProgram($state, $output);

