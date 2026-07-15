use strict;
use warnings;
use JSON;

my $json_file = 'tasks_full.json';
my $csv_file  = 'scenario_list.csv';

# Lecture du JSON
open my $jf, '<', $json_file or die "❌ Impossible d’ouvrir $json_file : $!\n";
local $/;
my $json_text = <$jf>;
close $jf;

my $data = decode_json($json_text);

# Filtrage des scénarios "branch: master"
my @scenarios;
foreach my $task (@{$data->{tasks}}) {
    next unless $task->{branch} && $task->{branch} eq 'master';
    my $name = $task->{name} // '(non défini)';
    my $uuid = $task->{id}   // '(non défini)';
    push @scenarios, { name => $name, uuid => $uuid };
}

# Tri alphabétique par nom
@scenarios = sort { lc($a->{name}) cmp lc($b->{name}) } @scenarios;

# Écriture du CSV
open my $cf, '>', $csv_file or die "❌ Impossible d’écrire dans $csv_file : $!\n";
print $cf "scenario_name,scenario_uuid\n";

foreach my $s (@scenarios) {
    print $cf "$s->{name},$s->{uuid}\n";
}

close $cf;
print "✅ Fichier CSV trié généré : $csv_file\n";
