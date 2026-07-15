
#!/usr/bin/env perl
# =============================================================================
#  Script : check_purge_binlogs.pl
#  Objet  : Analyse le dernier log mensuel "purge_binlogs_YYYY-MM.log" et soumet
#           un résultat passif au service Centreon (API REST v2) :
#           - Contrôle d’âge du fichier (CRITICAL si > 1800 s)
#           - Scan des N dernières lignes (détection des motifs d’erreurs)
#           - Soumission centralisée à l’API (OK/CRITICAL/UNKNOWN), perfdata incluse
#
#  Contexte : Centreon (QUALIF/PROD) – service passif `check_purge_binlogs`
#  Auteur   : Loïc Dinh Van Sang (Intégrateur) – Nouméa, Province Sud
#
#  Prérequis :
#    - Perl + modules : Getopt::Long, File::stat, JSON, LWP::UserAgent, POSIX, IO::Handle
#    - Accès réseau à l’API Centreon (pas de proxy requis dans l’infra actuelle)
#    - Service Centreon configuré pour accepter les résultats passifs
#    - Token API valide avec droits de soumission sur HOST_ID/SERVICE_ID
#
#  Paramètres par défaut :
#    - Dossier logs : /var/log/centreon/purge_binlogs
#    - Fichiers     : purge_binlogs_YYYY-MM.log
#    - Fenêtre tail : 30 lignes
#    - API base     : $ENV{CENTREON_API_BASE} ou URL par défaut (ci-dessous)
#    - Token        : $ENV{CENTREON_API_TOKEN} ou valeur de secours (QUALIF)
#    - IDs cible    : HOST_ID=21322, SERVICE_ID=265582
#
#  Politique d’états :
#    - OK       : Fichier trouvé, âge ≤ 1800 s, aucune erreur détectée
#    - CRITICAL : Dossier introuvable OU aucun fichier OU fichier trop ancien
#                 OU au moins un motif d’erreur trouvé dans la fenêtre tail
#    - UNKNOWN  : Échec d’accès/lecture (opendir/tail/open/stat)
#
#  Perfdata :
#    - errors_found_last_tail=X;;;0;   (X = nombre de motifs d’erreurs détectés)
#
#  Journalisation :
#    - `--verbose` produit des traces horodatées : sélection/tri fichiers,
#      mtime/age, lignes lues, matches, payload JSON, réponse HTTP, etc.
#
#  Historique versions :
#    - 2025-12-02 : v1.2 – Soumission API centralisée dans return_and_exit(),
#                   correction des “early exits” (fichier trop vieux, erreurs accès)
#    - 2025-12-01 : v1.1 – Ajout des regex d’erreurs & perfdata
#    - 2025-11-30 : v1.0 – Version initiale (soumission seulement en fin de flux)
# =============================================================================

use strict;
use warnings;
use utf8;
use open qw(:std :utf8);
use Getopt::Long;
use File::stat;
use JSON qw(encode_json);
use LWP::UserAgent;
use POSIX qw(strftime);
use IO::Handle;

binmode STDOUT, ':utf8';
STDOUT->autoflush(1);

use constant {
    STATE_OK       => 0,
    STATE_WARNING  => 1,
    STATE_CRITICAL => 2,
    STATE_UNKNOWN  => 3,
};

# -----------------------------
# Paramètres (inchangés)
# -----------------------------
my $log_dir     = "/var/log/centreon/purge_binlogs";
my $tail_lines  = 30;
my $api_base    = $ENV{CENTREON_API_BASE};
my $api_token   = $ENV{CENTREON_ADMIN_API_TOKEN};
my $api_timeout = 10;

# IDs cibles (inchangés)
my $HOST_ID     = 21322; 	#SLI-CENTREON-C1-QUL
my $SERVICE_ID  = 265582;       #Check_Purge_Binlogs

# CLI
my $verbose = 0;
Getopt::Long::Configure("bundling");
GetOptions(
    "verbose|v!" => \$verbose,
    "help!"      => \&usage,
) or usage();

# -----------------------------
# Helpers
# -----------------------------
sub ts  { strftime("%Y-%m-%d %H:%M:%S", localtime()) }
sub say { my ($m) = @_; print "[" . ts() . "] $m\n"; }

# --------------------------------------------------------------------------
# Soumission du résultat passif au service Centreon (API v2)
# --------------------------------------------------------------------------
sub submit_to_centreon {
    my ($state, $msg, $perf) = @_;

    # Concatène perfdata après un pipe (format attendu par Centreon)
    my $output = (defined $perf && length $perf) ? "$msg | $perf" : $msg;

    my $ua = LWP::UserAgent->new(timeout => $api_timeout);
    $ua->default_header('Content-Type' => 'application/json');
    $ua->default_header('X-AUTH-TOKEN' => $api_token);

    my $submit_url = "$api_base/monitoring/hosts/$HOST_ID/services/$SERVICE_ID/submit";
    my $payload    = { status => int($state), output => $output };
    my $json_body  = encode_json($payload);

    say("Soumission API: URL=$submit_url") if $verbose;
    say("Payload: $json_body")             if $verbose;

    my $res = $ua->post($submit_url, Content => $json_body);
    say("Reponse HTTP: " . $res->status_line)             if $verbose;
    say("Corps: " . ($res->decoded_content // '<empty>')) if $verbose;
}

# --------------------------------------------------------------------------
# Sortie centralisée : soumet à l'API puis quitte
# --------------------------------------------------------------------------
sub return_and_exit {
    my ($state, $msg, $crit_count) = @_;
    my $perf = sprintf("errors_found_last_tail=%d;;;0;", $crit_count);

    # -> Soumission passive au service Centreon (toujours, quel que soit le chemin)
    submit_to_centreon($state, $msg, $perf);

    # -> Sortie console (utile pour cron / logs)
    print "$msg\n $perf\n";
    exit $state;
}

# ============================================================================
# Étape 1 : Sélection du fichier le plus récent
# ============================================================================
say("=== Debut analyse des logs ===") if $verbose;
say("Parametres: log_dir=$log_dir tail_lines=$tail_lines api_base='$api_base'") if $verbose;

if (!-d $log_dir) {
    return_and_exit(STATE_CRITICAL, "CRITICAL: Dossier des logs introuvable: $log_dir", 0);
}

opendir(my $dh, $log_dir) or return_and_exit(STATE_UNKNOWN, "UNKNOWN: Impossible d'ouvrir le dossier $log_dir", 0);
my @candidates = grep { /^purge_binlogs_\d{4}-\d{2}\.log$/ && -f "$log_dir/$_" } readdir($dh);
closedir($dh);

if (!@candidates) {
    return_and_exit(STATE_CRITICAL, "CRITICAL: Aucun fichier purge_binlogs_YYYY-MM.log trouve dans $log_dir", 0);
}

say("Avant tri (mtime reel):") if $verbose;
for my $f (@candidates) {
    my $p  = "$log_dir/$f";
    my $mt = -f $p ? stat($p)->mtime : 0;
    say(sprintf(" -> %s (mtime=%d, %s)", $f, $mt, strftime("%Y-%m-%d %H:%M:%S", localtime($mt)))) if $verbose;
}

say("Tri des candidats par mtime decroissant ...") if $verbose;
@candidates = sort {
    my $ma = -f "$log_dir/$a" ? stat("$log_dir/$a")->mtime : 0;
    my $mb = -f "$log_dir/$b" ? stat("$log_dir/$b")->mtime : 0;
    $mb <=> $ma   # plus récent en premier
} @candidates;

say("Ordre apres tri: " . join(", ", @candidates)) if $verbose;
for my $f (@candidates) {
    my $p  = "$log_dir/$f";
    my $mt = -f $p ? stat($p)->mtime : 0;
    say(sprintf(" -> %s (mtime=%d, %s)", $f, $mt, strftime("%Y-%m-%d %H:%M:%S", localtime($mt)))) if $verbose;
}

my $latest_file = "$log_dir/$candidates[0]";
say("Fichier selectionne: $latest_file") if $verbose;

my $st = stat($latest_file);
if ($st) {
    my $age_sec = time() - $st->mtime;
    say(sprintf("mtime=%d (%s), age_sec=%d", $st->mtime, strftime("%Y-%m-%d %H:%M:%S", localtime($st->mtime)), $age_sec)) if $verbose;

    # ---- Correctif clé : en cas de fichier trop ancien, on soumet CRITICAL puis on quitte
    if ($age_sec > 1800) {
        return_and_exit(STATE_CRITICAL,
            sprintf("CRITICAL: Fichier trop ancien: %s (age %d s > 1800 s)", $latest_file, $age_sec),
            1);
    }
} else {
    # Si stat() échoue, on signale UNKNOWN et on soumet
    return_and_exit(STATE_UNKNOWN, "UNKNOWN: stat() impossible sur $latest_file", 0);
}

# ============================================================================
# Étape 2 : Lecture des dernières lignes et détection CRITICAL
# ============================================================================
say("Lecture des $tail_lines dernieres lignes via " . (-x "/usr/bin/tail" ? "tail" : "fallback Perl")) if $verbose;

my @critical_patterns = (
    qr/^Erreur\s*:.*option inconnue detectee.*$/,
    qr/^Erreur\s*:.*impossible de se connecter a MySQL via .*$/,
    qr/^Erreur\s*:.*log_bin desactive$/,
    qr/^Erreur\s*:.*aucun binlog actif trouve.*$/,
    qr/^Erreur\s*:.*purge echouee pour .+$/,
);

my @lines;
if (-x "/usr/bin/tail") {
    open(my $ph, "-|", "/usr/bin/tail", "-n", $tail_lines, $latest_file)
        or return_and_exit(STATE_UNKNOWN, "UNKNOWN: Echec d'execution de tail", 0);
    @lines = <$ph>;
    close $ph;
} else {
    open(my $fh, "<", $latest_file)
        or return_and_exit(STATE_UNKNOWN, "UNKNOWN: Impossible d'ouvrir $latest_file", 0);
    my @all = <$fh>;
    close $fh;
    @lines = @all > $tail_lines ? @all[-$tail_lines..$#all] : @all;
}

say("Nombre de lignes lues: " . scalar(@lines)) if $verbose;
if ($verbose) {
    my $i = 0;
    for my $l (@lines) {
        chomp $l;
        say(sprintf("L%03d: %s", ++$i, $l));
    }
}

my $crit_count = 0;
my @crit_hits;

say("Recherche des motifs CRITICAL dans les $tail_lines dernieres lignes ...") if $verbose;
for my $line (@lines) {
    chomp $line;
    for my $re (@critical_patterns) {
        if ($line =~ $re) {
            $crit_count++;
            push @crit_hits, $line;
            say("MATCH CRITICAL: $line") if $verbose;
            last;
        }
    }
}

say("Resultat recherche: crit_count=$crit_count") if $verbose;
if (@crit_hits && $verbose) {
    say("Lignes qui matchent (CRITICAL):");
    say(" -> $_") for @crit_hits;
}

# État final de l'analyse
my $state  = ($crit_count > 0) ? STATE_CRITICAL : STATE_OK;
my $status = ($state == STATE_CRITICAL) ? "CRITICAL" : "OK";
my $msg    = sprintf(
    "%s: Fichier surveille: %s\n Fenetre: %d lignes\n %s",
    $status, $latest_file, $tail_lines,
    $crit_count > 0 ? sprintf("%d probleme(s) detecte(s).", $crit_count)
                    : "Aucun message probleme detecte."
);

# ============================================================================
# Sortie finale : soumet et quitte (un seul point de sortie)
# ============================================================================
return_and_exit($state, $msg, $crit_count);

# ============================================================================
# Aide
# ============================================================================
sub usage {
    print << "HELP";
Usage: $0 [options]
  --verbose -v  Mode verbeux (trace horodatée détaillée)
  --help        Affiche cette aide

Fonctionnement :
  - Analyse le fichier de log le plus récent dans $log_dir.
  - Vérifie son âge et recherche des erreurs dans les $tail_lines dernières lignes.
  - Soumet le résultat au service Centreon via API REST v2 AVANT de quitter.

Conditions des états :
  OK       : Fichier trouvé, age <= 1800 s, aucune erreur détectée.
  CRITICAL : Aucun fichier trouvé OU fichier trop ancien (>1800 s) OU erreurs détectées.
  UNKNOWN  : Impossible d'accéder au dossier/fichier ou échec de lecture.

Erreurs recherchées dans les $tail_lines dernières lignes :
  - "Erreur : option inconnue detectee. Utilisez --help pour la liste des options."
  - "Erreur : impossible de se connecter a MySQL via ..."
  - "Erreur : log_bin desactive"
  - "Erreur : aucun binlog actif trouve (verifiez log_bin et droits)."
  - "Erreur : purge echouee pour ..."

Perfdata :
  errors_found_last_tail=X;;;0; (X = nombre d'erreurs detectees)
HELP
    exit STATE_UNKNOWN;
}

