#!/usr/bin/perl
use strict;
use warnings;
use Getopt::Long;
use LWP::UserAgent;
use JSON;
use HTTP::Request;
use lib '/usr/lib/centreon/plugins/optnc/centreon-snmp-plugin-utils/libs';
use MySnmpUtils;
use MyUtils qw(OK WARNING CRITICAL UNKNOWN);

#Fonction pour quitter le programme avec un code de sortie et un message
sub exitProgram {
    my ($code, $message) = @_;
    print $message."\n";
    exit $code;
}

my $options = {};
my $help;
my $getOptError = GetOptions (
    "hostname=s"	=> \$options->{hostname},
    "servicename=s"	=> \$options->{servicename},
    "api_url=s"		=> \$options->{api_url},
    "token=s"		=> \$options->{token},
    "gcpkeyfilepath=s"	=> \$options->{gcpkeyfilepath},
    "metric1=s"		=> \$options->{metric1},
    "metric2=s"		=> \$options->{metric2},
    "help"             	=> \$help,
);

#Fonction pour afficher l'aide
sub print_help {
    print <<"END_HELP";
Usage: $0 --hostname=<host> --servicename=<name> --api_url=<url> --token=<token> --gcpkeyfilepath=<path> --metric1=<value> --metric2=<value> [--help]

Required options:
  --hostname         Nom d'hôte cible
  --servicename      Nom du service supervisé
  --api_url          URL de l'API à interroger
  --token            Jeton d'authentification
  --gcpkeyfilepath   Chemin vers le fichier de clé GCP
  --metric1          Première métrique à analyser
  --metric2          Deuxième métrique à analyser

Optional:
  --help             Affiche cette aide
END_HELP
}


# Si l'utilisateur demande l'aide, on affiche l'aide et on quitte proprement
if ($help) {
    print_help();
    exitProgram(OK, "Help displayed.");
}

if (!$getOptError) {
    print_help();
    exitProgram(UNKNOWN, "Unknown option(s) or invalid values are specified. Check option --help");
}

# Liste des options obligatoires
my @required_options = qw(hostname servicename api_url token gcpkeyfilepath metric1 metric2);

# Détection des options manquantes
my @missing;
foreach my $opt (@required_options) {
    push @missing, "--$opt" unless defined $options->{$opt};
}

# Si des options sont manquantes, afficher l'aide et les erreurs
if (@missing) {
    print_help();
    my $missing_str = join("\n  ", @missing);
    exitProgram(UNKNOWN, <<"END_MSG");
Missing required option(s):
  $missing_str

Please check the usage above or run with --help for more information.
END_MSG
}

#On recupère les options
my $host	= $options->{'hostname'};
my $service     = $options->{'servicename'};
my $api_url	= $options->{'api_url'};
my $token	= $options->{'token'};
my $key_file	= $options->{'gcpkeyfilepath'};
my $metric1	= $options->{'metric1'};
my $metric2	= $options->{'metric2'};

# On crée l'agent utilisateur
my $ua = LWP::UserAgent->new;

# On construit l'URL avec les paramètres GET
my $url = "$api_url?action=list&object=centreon_realtime_services&viewType=all&sortType=name&searchHost=$host&search=$service&fields=description,host_name,state";

#print "$url\n";

# Créer la requête HTTP GET
my $req = HTTP::Request->new(GET => $url);
$req->header('Accept' => 'application/json');
$req->header('centreon-auth-token' => $token);

# On envoie la requête
my $res = $ua->request($req);

# Si on a une erreur lors de la requête
if (!$res->is_success) {
    exitProgram(1, "HTTP error: ".$res->status_line);
}


# On tente de décoder le contenu JSON de la réponse HTTP
my $data = eval { decode_json($res->decoded_content) };

# On verifie si une erreur s'est produite pendant le décodage ou si le résultat n'est pas un tableau, ou si le tableau est vide
if ($@ || ref($data) ne 'ARRAY' || !@$data) {
    exitProgram(1, "Service '$service' sur l'hôte '$host introuvable");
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
#my $output = "Statut du service '$service' sur l'hôte '$host' : $status_text ($state)\n";
my $output = "$status_text ($state)\n"; 
# print "Statut du service '$service' sur l'hôte '$host' : $text ($state)\n";
# exitProgram($state, $output);

##########################################

# Définition des variables
# Pour GCP
my $plugin_path     = "/usr/lib/centreon/plugins//centreon_gcp_management_stackdriver_api.pl";
my $plugin_type     = "cloud::google::gcp::management::stackdriver::plugin";
my $mode            = "get-metrics";
my $proxyurl        = "";
#my $key_file        = "/usr/lib/centreon/plugins/optnc/gcp/cbs-interfaces-polyconseil-dev/secrets/cbs-interfaces-polyconseil-dev-73effb5850b7.json";
my $scope_endpoint  = "https://www.googleapis.com/auth/cloud-platform";
my $http_backend    = "curl";
my $dimension_name  = "resource.labels.project_id";
my $dimension_operator = "equals";
my $dimension_value = "cbs-interfaces-polyconseil-dev";
my $api             = "logging.googleapis.com";
#my $timeframe       = "300";
my $aggregation     = "total";
my $warning_metric  = "";
my $critical_metric = "0";
my $verbose         = "--verbose";

# Fonction pour construire et exécuter une commande
sub run_plugin {
    my ($metric, $timeframe) = @_;
    
    my $cmd = "$plugin_path " .
              "--plugin=$plugin_type " .
              "--mode=$mode " .
              "--proxyurl='$proxyurl' " .
              "--key-file='$key_file' " .
              "--scope-endpoint='$scope_endpoint' " .
              "--http-backend=$http_backend " .
              "--dimension-name='$dimension_name' " .
              "--dimension-operator='$dimension_operator' " .
              "--dimension-value='$dimension_value' " .
              "--api='$api' " .
              "--metric='$metric' " .
              "--timeframe='$timeframe' " .
              "--aggregation='$aggregation' " .
              "--warning-metric='$warning_metric' " .
              "--critical-metric='$critical_metric' " .
              "$verbose";

    # print "Exécution de la commande :\n$cmd\n\n";
    my $output = `$cmd`;
    my $exit_code = $? >> 8;

    chomp($output) if defined($output);
    $output = "Aucun job sur les dernières 24H.\n" if $output =~ /^OK:\s*$/;

    #print "Sortie du plugin : $output\n";
    #print "Code de sortie : $exit_code\n\n";
    return { 
    	code   => $exit_code,
	sortie => $output,
	command => $cmd
	};
}

# On vérifier qu'au moins un job a été lancé (métrique : user/job-aller-is-trigger) sur les dernières 24H
my $exit = run_plugin($metric1, 86400);
#print "Code de sortie : '$exit->{code}'\n"; 
#print "Output : '$output '\n";
if ($exit ->{code} == 0)  {
    $output = $exit->{sortie};	
    exitProgram(1, $output);
} 
elsif ($exit ->{code} == 3) {
    $output = "Echec de la commande : $exit->{command}\n$exit->{sortie}\n";	
    exitProgram(2, $output);
}


# Récupération des deux métriques
#my $exit1 = run_plugin("user/job-aller-is-trigger");
my $exit1 = run_plugin($metric1, 300);
#my $exit2 = run_plugin("user/input-files-missing-aller-errors");
my $exit2 = run_plugin($metric2, 300);

if ($exit1 == 0 && $exit2 == 0) {
    $status_text = $map{$state};	
    $output = "Previous status : '$status_text'\n";
    exitProgram($state, $output);
}
elsif ($exit1 >= 0 && $exit2 == 0) {
    $output = "OK : Le job a été relancé mais il n'y a pas eu d'erreur.\n";
    exitProgram(0, $output);

}
elsif ($exit1 >= 0 && $exit2 >= 0) {
    $output = "CRITICAL : Le job a été relancé mais il y a eu une erreur.\n";
    exitProgram(2, $output);
}

1;
