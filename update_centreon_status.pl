#!/usr/bin/env perl

use strict;
use warnings;
use LWP::UserAgent;
use HTTP::Request::Common qw(POST GET);
use JSON;
use Text::CSV;
use Getopt::Long;

# Configuration
my $centreon_url = "https://sli-centreon-c1-qul.intranet.opt";
my $login_endpoint = "/centreon/api/latest/login";
my $submit_result_endpoint = "/centreon/api/latest/monitoring/resources/submit";
my $logout_endpoint = "/centreon/api/latest/logout";

my $username = 'admin';  
my $password = 'hZ?1TLTu2YAp';    

# Gestion des options
my $verbose = 0;
GetOptions("verbose" => \$verbose);

# Crée un nouvel utilisateur agent
my $ua = LWP::UserAgent->new;

# Fonction pour se connecter et récupérer le token
sub get_auth_token {
    my $login_url = $centreon_url . $login_endpoint;
    my $credentials = {
        security => {
            credentials => {
                login => $username,
                password => $password,
            }
        }
    };
    my $response = $ua->request(POST $login_url, Content => encode_json($credentials));
    die "Erreur de connexion: " . $response->status_line unless $response->is_success;

    my $content = decode_json($response->decoded_content);

    print "Token récupéré: $content->{security}->{token}\n" if $verbose;

    return $content->{security}->{token};
}

# Fonction pour soumettre un résultat à un service ou un hôte
sub submit_results {
    my ($auth_token, $resources) = @_;

    my $headers = ['X-AUTH-TOKEN' => $auth_token];

    my $data = { resources => $resources };

    # Convertir manuellement le hash en JSON
    my $json_payload = "{ \"resources\": [";
    my @json_resources;

    foreach my $resource (@$resources) {
        my $json_resource = sprintf('{
            "type": "%s",
            "id": %d,
            "status": %d,
            "output": "%s",
            "parent": { "id": %d },
            "performance_data": %s
        }',
        $resource->{type},
        $resource->{id},
        $resource->{status},
        $resource->{output},
        $resource->{parent}->{id},
        defined $resource->{performance_data} ? '"' . $resource->{performance_data} . '"' : 'null'
        );
        push @json_resources, $json_resource;
    }

    $json_payload .= join(",", @json_resources);
    $json_payload .= "]}";

    print "Envoi des données JSON : $json_payload\n" if $verbose;

    my $submit_url = $centreon_url . $submit_result_endpoint;
    my $response = $ua->post($submit_url, Content_Type => 'application/json', Content => $json_payload, @$headers);

    print "Réponse du serveur : " . $response->decoded_content . "\n" if $verbose;

    die "Erreur de soumission: " . $response->status_line unless $response->is_success;
}

# Fonction pour se déconnecter
sub logout {
    my ($auth_token) = @_;
    my $headers = ['X-AUTH-TOKEN' => $auth_token];

    my $logout_url = $centreon_url . $logout_endpoint;
    my $response = $ua->get($logout_url, @$headers);

    print "Déconnexion réussie.\n" if $verbose;

    die "Erreur de déconnexion: " . $response->status_line unless $response->is_success;
}

# Lecture du fichier CSV et soumission des résultats
sub update_statuses_from_csv {
    my ($csv_file_path) = @_;
    my $auth_token = get_auth_token();

    my $csv = Text::CSV->new({ binary => 1, auto_diag => 1, sep_char => ';', quote_char => '"' });
    open my $fh, "<:encoding(utf8)", $csv_file_path or die "Impossible d'ouvrir le fichier CSV: $!";

    $csv->column_names($csv->getline($fh));
    print "Colonnes CSV détectées : " . join(", ", $csv->column_names()) . "\n" if $verbose;

    my @resources;

    while (my $row = $csv->getline_hr($fh)) {
        # Debug: Afficher tout le contenu de la ligne
        print "Contenu de la ligne : " . join(", ", map { "$_: $row->{$_}" } keys %$row) . "\n" if $verbose;

        my $resource_type = "service";  # On suppose qu'il s'agit de services
        my $resource_id = int($row->{service_id});
        my $status = int($row->{state});  # 0, 1, 2, ou 3
        my $output = $row->{output};
        my $parent_id = int($row->{host_id});
        my $performance_data = undef;  # Si aucune donnée de performance n'est fournie

        print "Ajout de la ressource ID: $resource_id, Type: $resource_type, Statut: $status, Parent ID: $parent_id\n" if $verbose;

        push @resources, {
            type => $resource_type,
            id => $resource_id,
            status => $status,
            output => $output,
            parent => {
                id => $parent_id
            },
            performance_data => $performance_data
        };
    }

    close $fh;

    # Soumettre toutes les ressources en une seule requête
    submit_results($auth_token, \@resources);

    logout($auth_token);
}

# Chemin du fichier CSV (à mettre à jour selon votre environnement)
my $csv_file_path = '/tmp/services_id_qul-state-output.csv';
update_statuses_from_csv($csv_file_path);
