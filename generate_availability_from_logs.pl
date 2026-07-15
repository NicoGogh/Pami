#!/usr/bin/perl
use strict;
use warnings;
use DBI;
use Getopt::Long;
use POSIX qw(strftime);

# --- Paramètres par défaut ---
my $start_date;
my $end_date;
my $output_dir = '/tmp';
my $email_to;
my $debug = 0;

# --- Parsing des arguments ---
GetOptions(
    'start=s'      => \$start_date,
    'end=s'        => \$end_date,
    'output-dir=s' => \$output_dir,
    'email=s'      => \$email_to,
    'debug'        => \$debug
);

# Si start/end non définis, utiliser le mois dernier
unless ($start_date && $end_date) {
    my $start_calc = `date --date='last month' +'%Y-%m-01'`; chomp($start_calc);
    my $end_calc   = `date +'%Y-%m-01'`; chomp($end_calc);
    $start_date = $start_calc;
    $end_date   = $end_calc;
}

# --- Connexion MySQL ---
my $dbh = DBI->connect("DBI:mysql:centreon_storage", "noc_ro", "noc_ro", {
    RaiseError => 1,
    mysql_enable_utf8 => 1
});
my $dbh_ref = DBI->connect("DBI:mysql:ref_site", "noc_ro", "noc_ro", {
    RaiseError => 1,
    mysql_enable_utf8 => 1
});

# --- Conversion dates en timestamp ---
my $start_ts = `date -d "$start_date" +%s`; chomp($start_ts);
my $end_ts   = `date -d "$end_date" +%s`;   chomp($end_ts);
my ($month, $year) = $start_date =~ /-(\d{2})-(\d{2})$/;
my $output_file = "$output_dir/availability_from_logs_${month}_${year}.csv";

open(my $fh, '>', $output_file) or die "Erreur d'ouverture : $!";
print $fh "Host,Availability %,UP Time (s),WARNING Time (s),DOWN Time (s),Trigramme,Moyenne Clients\n";

# --- Chargement des infos clients ---
my %clients;
my $client_q = $dbh_ref->prepare("SELECT trig, `Moyenne de nb_user` FROM RBS_Nb_clients");
$client_q->execute();
while (my ($trig, $nb) = $client_q->fetchrow_array) {
    $clients{$trig} = $nb;
}
$dbh_ref->disconnect;

# --- Récupération des hôtes et services ---
my $sth_ids = $dbh->prepare(qq{
    SELECT h.host_id, h.host_name, s.service_id
    FROM centreon.host h
    JOIN centreon.host_service_relation hsr ON h.host_id = hsr.host_host_id
    JOIN centreon.service s ON hsr.service_service_id = s.service_id
    WHERE h.host_name LIKE 'RAD-RBS-%'
    AND s.service_description = 'Service Global'
});
$sth_ids->execute();

my @targets;
while (my ($host_id, $host_name, $service_id) = $sth_ids->fetchrow_array) {
    push @targets, { host_id => $host_id, host_name => $host_name, service_id => $service_id };
}

print "🔄 Traitement de ", scalar(@targets), " hôtes...\n";

# --- Traitement principal ---
my $i = 0;
foreach my $entry (@targets) {
    $i++;
    my ($host_id, $host_name, $service_id) = @$entry{qw/host_id host_name service_id/};

    printf("[%3d%%] (%d/%d) - Traitement de %s...\n", int($i * 100 / @targets), $i, scalar @targets, $host_name);

    my $sth_logs = $dbh->prepare(qq{
        SELECT ctime, status
        FROM centreon_storage.logs
        WHERE host_id = ?
        AND service_id = ?
        AND ctime BETWEEN ? AND ?
        AND type = 1
        ORDER BY ctime
    });
    $sth_logs->execute($host_id, $service_id, $start_ts, $end_ts);

    my ($last_ts, $last_state);
    my %durations = (0 => 0, 1 => 0, 2 => 0);

    while (my ($ts, $state) = $sth_logs->fetchrow_array) {
        if (defined $last_ts && defined $last_state) {
            my $delta = $ts - $last_ts;
            $durations{$last_state} += $delta;
        }
        $last_ts    = $ts;
        $last_state = $state;
    }

    unless (defined $last_ts) {
        print $fh "$host_name,Inconnu,0,0,0,,\n";
        next;
    }

    if ($last_ts < $end_ts) {
        $durations{$last_state} += ($end_ts - $last_ts);
    }

    my $total = $durations{0} + $durations{1} + $durations{2};
    my $avail = $total > 0 ? sprintf("%.2f", ($durations{0} / $total) * 100) : "0.00";

    my ($trigramme) = $host_name =~ /^RAD-RBS-([^-_]+)/;
    my $nb_clients = defined $clients{$trigramme} ? $clients{$trigramme} : '';

    print $fh "$host_name,$avail,$durations{0},$durations{1},$durations{2},$trigramme,$nb_clients\n";

    if ($debug) {
        print "DEBUG: $host_name → UP=$durations{0} WARNING=$durations{1} DOWN=$durations{2} AVAIL=$avail%\n";
    }
}
close($fh);
$dbh->disconnect;

# --- Envoi par email (si précisé) ---
if ($email_to) {
    print "📨 Envoi du fichier à $email_to...\n";
    my $cmd = qq{
        echo "Veuillez trouver ci-joint le rapport de disponibilité RBS sur la période $start_date au $end_date." | 
        mailx -s "Rapport disponibilité RBS - $month/$year" -a "$output_file" -c DT-CSNO-Admin\@opt.nc "$email_to"
    };
    system($cmd) == 0 or warn "Échec de l'envoi email.";
    unlink $output_file or warn "Impossible de supprimer $output_file";
    print "🧹 Fichier supprimé après envoi.\n";
} else {
    print "\n✅ Rapport généré : $output_file\n";
}
