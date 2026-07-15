#!/usr/bin/perl
use strict;
use warnings;
use Getopt::Long;
use Scalar::Util qw(looks_like_number);
use HTTP::Tiny;
use MIME::Base64;
use JSON qw(decode_json encode_json);

use constant {
    OK       => 0,
    WARNING  => 1,
    CRITICAL => 2,
    UNKNOWN  => 3,
};

my $options = {};
my $getOptError = GetOptions(
    $options,
    "help",
    "protocol=s",
    "port=i",
    "host=s",
    "user=s",
    "password=s",
    "index=s",
    "low-warning:i",
    "low-critical:i",
    "high-warning:i",
    "high-critical:i",
    "date-field=s",
    "last-hours=i",
    "last-days=i",
);

if (defined($options->{help})) {
    print_help();
}

# Affichage de l'help, si l'option --help est présente
sub print_help {
    print "Available plugin options:\n".
    "--protocol        (mandatory) HTTP or HTTPS connection to Opensearch|Elasticsearch.\n".
    "--port            (mandatory) Opensearch|Elasticsearch API TCP port.\n".
    "--host            (mandatory) Opensearch|Elasticsearch host.\n".
    "--user            (optional) Opensearch|Elasticsearch user to read API endpoints.\n".
    "--password        (optional) Opensearch|Elasticsearch password to authenticate opensearch user.\n".
    "--index           (mandatory) Opensearch|Elasticsearch index to monitor.\n".
    "--date-field      (mandatory) Index date field.\n".
    "--last-hours      (mandatory unless --last-days) period to request in hours.\n".
    "--last-days       (mandatory unless --last-hours) period to request in days.\n".
    "--low-warning     (optional) Warning state if the document count is lower than this threshold.\n".
    "--high-warning    (optional) Warning state if the document count is higher than this threshold.\n".
    "--low-critical    (optional) Critical state if the document count is lower than this threshold.\n".
    "--high-critical   (optional) Critical state if the document count is higher than this threshold.\n";
    exit UNKNOWN;
}
# Vérification des options passées en paramètre
if (!defined($getOptError) || !$getOptError) {
    exitProgram(UNKNOWN, "Error parsing options: $!");
}

# Renommage des options avec des tirets en options avec des underscores
renameOptionsWithUnderscores($options);

# Vérification des options passées en paramètre
my @requiredOptions = ( "protocol", "host", "index", "date_field", "port" );
foreach my $requiredOption (@requiredOptions) {
    if (!defined($options->{$requiredOption}) || $options->{$requiredOption} eq "") {
        exitProgram(UNKNOWN, "Option --".getOptionRealName($requiredOption)." is required");
    }
}

if ( $options->{protocol} !~ /^(http|https)$/i) {
    exitProgram(UNKNOWN, "Option --protocol must be 'http' or 'https'");
}

if ((!defined($options->{last_hours}) || $options->{last_hours} eq "")
    && (!defined($options->{last_days}) || $options->{last_days} eq "")) {
        exitProgram(UNKNOWN, "Option --last-hours or --last-days is required");
}

my @thresholds = ( "low_warning", "low_critical", "high_warning", "high_critical", "last_hours", "last_days" );
foreach my $threshold (@thresholds) {
    if (defined($options->{$threshold})) {
        if ($options->{$threshold}) {
            if (!looks_like_number($options->{$threshold}) || $options->{$threshold} <= 0) {
                exitProgram(UNKNOWN, "Option --".getOptionRealName($threshold)." must be a positive number");
            }
        } else {
            delete $options->{$threshold};
        }
    }
}
# Client HTTP
my $http = HTTP::Tiny->new(
    timeout => 15,
    verify_SSL => 0,
);

# vérifier que l'index existe et que le champs date est valide
validateDateField($http, $options);

# Compteur de documents dans l'index
my $docs = countDocuments(
    $http,
    $options,
    defined($options->{last_hours}) ? $options->{last_hours} : ($options->{last_days} * 24)
);

# Formatage des métriques
my $metrics = "|cdr=$docs" 
    .(defined($options->{low_warning}) ? " low_warning=".$options->{low_warning} : "")
    .(defined($options->{low_critical}) ? " low_critical=".$options->{low_critical} : "")
    .(defined($options->{high_critical}) ? " high_critical=".$options->{high_critical} : "")
    .(defined($options->{high_warning}) ? " high_warning=".$options->{high_warning} : "");

# Vérification des seuils, initialisation du statut du service, message de sortie du plugin
if (defined($options->{low_critical}) && $docs < $options->{low_critical}) {
    exitProgram(CRITICAL, "$docs CDRs on last ".$options->{last_hours}." hours, lower than threshold: ".$options->{low_critical}." CDRs" . $metrics);
} elsif (defined($options->{high_critical}) && $docs > $options->{high_critical}) {
    exitProgram(CRITICAL, "$docs CDRs on last ".$options->{last_hours}." hours, higher than threshold: ".$options->{high_critical}." CDRs" . $metrics);
} elsif (defined($options->{high_warning}) && $docs > $options->{high_warning}) {
    exitProgram(WARNING, "$docs CDRs on last ".$options->{last_hours}." hours, higher than threshold: ".$options->{high_warning}." CDRs" . $metrics);
} elsif (defined($options->{low_warning}) && $docs < $options->{low_warning}) {
    exitProgram(WARNING, "$docs CDRs on last ".$options->{last_hours}." hours, lower than threshold: ".$options->{low_warning}." CDRs" . $metrics);
} else {
    exitProgram(OK, "$docs CDRs on last ".$options->{last_hours}." hours" . $metrics);
}

# Renommage des options avec des tirets en options avec des underscores
sub renameOptionsWithUnderscores {
    my $options = shift;
    # Remplacer les tirets par des underscores dans les clés de $options
    foreach my $key (keys %$options) {
        my $new_key = $key;
        $new_key =~ s/-/_/g;
        if ($new_key ne $key) {
            $options->{$new_key} = delete $options->{$key};
        }
    }
    return $options;
}

sub getOptionRealName {
    my $name = shift;
    $name =~ s/\_/\-/g;
    return $name;
}

sub exitProgram {
    my ($code, $message) = @_;
    print $message."\n";
    exit $code;
}

sub auth_header {
    return {} unless defined $options->{user} && defined $options->{password};
    my $auth = encode_base64($options->{user}.":".$options->{password}, "");
    return { Authorization => "Basic $auth" };
}

sub validateDateField {
    my ($http, $opt) = @_;
    
    my $url = $opt->{protocol}."://".$opt->{host}.":".$opt->{port}."/".$opt->{index}."/_mapping";
    my $res = $http->get($url, { headers => auth_header() });

    if (!$res->{success}) {
        exitProgram(UNKNOWN, "Error retrieving mapping: $res->{status} $res->{reason}");
    }
    my $mapping;
    eval { $mapping = decode_json($res->{content}); };
    if ($@) {
        exitProgram(UNKNOWN, "Invalid JSON mapping received");
    }
    if (!%$mapping) {
        exitProgram(UNKNOWN, "Mapping returned empty object. Check that the index exists and contains documents.");
    }
    my $fieldExists = 0;
    foreach my $indexName (keys %$mapping) {
        my $properties = $mapping->{$indexName}{'mappings'}{'properties'} // {};
        if (exists $properties->{$opt->{date_field}} &&
            $properties->{$opt->{date_field}}{'type'} &&
            $properties->{$opt->{date_field}}{'type'} eq 'date') {
            $fieldExists = 1;
            last;
        }
    }

    if (!$fieldExists) {
        exitProgram(UNKNOWN, "Date field '$opt->{date_field}' not found in index '$opt->{index}'");
    }
    return 1;
}

sub countDocuments {
    my ($http, $opt, $lastHours) = @_;

    my $url = $opt->{protocol}."://".$opt->{host}.":".$opt->{port}."/".$opt->{index}."/_count";
    my $query = {
        query => {
            range => {
                $opt->{date_field} => {
                    gte => "now-${lastHours}h",
                    lte => "now"
                }
            }
        }
    };

    my $res = $http->post($url, {
        headers => {
            % {auth_header()},
            'Content-Type' => 'application/json'
        },
        content => encode_json($query),
    });
    if (!$res->{success}) {
        exitProgram(UNKNOWN, "Error retrieving count: $res->{status} $res->{reason}");
    }

    my $json;
    eval { $json = decode_json($res->{content}); };
    if ($@ || !defined $json->{count}) {
        exitProgram(UNKNOWN, "Invalid response from OpenSearch");
    }

    return $json->{count};
}
