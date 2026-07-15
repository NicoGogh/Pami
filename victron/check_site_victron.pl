#!/usr/bin/perl
# check_site_victron-v8.1.pl – Centreon/Nagios plugin for Victron VRM
#
# Modes:
#   --mode alarms         -> Compte les alarmes actives (hérité v7, conserve --warning/--critical)
#   --mode alarm-config   -> Liste la configuration des alarmes (hérité v7)
#   --mode alarm-by-name  -> Vérifie 1..n alarme(s) par filtrage sur meta_info.name (+ dataAttribute)
#
# alarm-by-name:
#   --filter-name <regex>      (OBLIGATOIRE) regex sur meta_info.name (insensible à la casse par défaut)
#   --filter-attr <regex>      (optionnel)   regex sur meta_info.dataAttribute
#   --attr-equals <string>     (optionnel)   égalité stricte sur meta_info.dataAttribute (mutuel. exclusif avec --filter-attr)
#   --case-sensitive           rend les regex sensibles à la casse
#   --require-unique           exige une correspondance unique (défaut: activé)
#   --allow-multiple           autorise plusieurs correspondances (désactive require-unique)
#   --status-policy <binary|enum>  (def: binary)
#       binary: CRITICAL si alarm_active=true ; OK sinon
#       enum  : status =~ /Alarm/ => CRITICAL ; /Warning/ => WARNING ; sinon OK
#
# Auth:     X-Authorization: Token <access_token>
# Endpoint: https://vrmapi.victronenergy.com/v2/installations/<idSite>/alarms
#
# Notes:
#  - Conserve la logique HTTP du v7 : backoff 429/5xx + 'Retry-After'
#  - Sorties Centreon avec --no-extended pour éviter les mtrxs indésirables
#
use strict;
use warnings;
use LWP::UserAgent;
use HTTP::Request;
use Getopt::Long qw(:config no_ignore_case bundling);
use JSON qw(decode_json);
use Time::HiRes qw(sleep);

use constant {
  OK       => 0,
  WARNING  => 1,
  CRITICAL => 2,
  UNKNOWN  => 3,
};

# -------------------------
# Helpers
# -------------------------
sub exitProgram {
  my ($code, $short, $perfdata, $long) = @_;
  my $out = $short;
  $out .= " | $perfdata" if defined $perfdata && $perfdata ne '';
  $out .= "\n$long"      if defined $long      && $long ne '';
  print "$out\n";
  exit $code;
}

sub print_help {
  my $msg = <<'EOT';
Plugin Centreon - Victron VRM (v8.1)

USAGE:
  perl check_site_victron-v8.1.pl --idSite <ID> --token <TOKEN> [--mode <m>] [options]

MODES:
  alarms           Compte les alarmes actives (global) ; supporte --warning/--critical (nb d'alarmes)
  alarm-config     Liste la configuration des alarmes (seuils/hystérésis si présents)
  alarm-by-name    Vérifie la/les alarme(s) correspondant à un nom (+ attribut), pour 1 service = 1 alarme

OPTIONS GENERALES:
  --idSite <ID>           (Obligatoire) Identifiant de l'installation VRM
  --token <TOKEN>         (Obligatoire) Access token VRM ("Token <...>")
  --timeout <sec>         Timeout HTTP (def: 10)
  --retries <n>           Tentatives sur 429/5xx (def: 2)
  --no-extended           Supprime l'extended output (après la perfdata)
  -v, --verbose           Verbosité (une fois=infos, deux=debug HTTP)
  -h, --help              Aide

[alarms]
  --warning [n]           Seuil WARNING sur le nombre d'alarmes actives (optionnel)
  --critical [n]          Seuil CRITICAL sur le nombre d'alarmes actives (optionnel)
  (si les seuils sont absents: CRITICAL s'il y a ≥1 alarme active, sinon OK)

[alarm-by-name]
  --filter-name <regex>   (Obligatoire) Filtre regex sur meta_info.name (def: insensible à la casse)
  --filter-attr <regex>   Filtre regex sur meta_info.dataAttribute (optionnel)
  --attr-equals <string>  Egalité stricte sur meta_info.dataAttribute (mutuel. exclusif avec --filter-attr)
  --case-sensitive        Sensible à la casse pour les regex
  --require-unique        Exige une correspondance unique (def: oui)
  --allow-multiple        Autorise plusieurs correspondances (désactive require-unique)
  --status-policy <binary|enum>  Politique de statut (def: binary)

STATUTS:
  binary: CRITICAL si au moins une alarme correspondante est "active"; sinon OK
  enum:   mappe meta_info.status: /Alarm/ => CRITICAL ; /Warning/ => WARNING ; sinon OK

NOTES:
  - Authentification: entête HTTP 'X-Authorization: Token <token>'
  - L'API applique un rate-limit (HTTP 429) avec 'Retry-After'; le plugin respecte ce délai
EOT
  ;
  exitProgram(UNKNOWN, "Help", "", $msg);
}

# parse "53.80 V" -> (53.80,"V") ; "87.8 %" -> (87.8,"%")
sub _parse_value_unit {
  my ($s) = @_;
  return (undef, undef) unless defined $s;
  if ($s =~ /(-?\d+(?:\.\d+)?)\s*([%A-Za-z]+)?/) {
    my ($val,$unit) = ($1, $2 // '');
    return ($val,$unit);
  }
  return (undef, undef);
}

# small safe label for perfdata
sub _safe_label {
  my ($s) = @_;
  $s //= '';
  $s =~ s/['\\]/_/g;
  return $s;
}

# trim
sub _trim {
  my ($s) = @_;
  return "" unless defined $s;
  $s =~ s/^\s+//; $s =~ s/\s+$//;
  return $s;
}

# thresholds normalization (like v7)
sub _normalize_threshold {
  my ($v) = @_;
  return undef unless defined $v;             # absent
  $v = _trim($v);
  return undef if $v eq '';                   # vide => ignoré
  return $1   if $v =~ /^-?\d+$/;             # entier
  return undef;                               # tout autre => ignoré
}

# -------------------------
# Options
# -------------------------
my ($idSite, $token, $mode, $timeout, $retries, $help, $verbose, $no_extended);
my ($warn, $crit);
my ($filter_name, $filter_attr, $attr_equals, $case_sensitive, $require_unique, $allow_multiple, $status_policy);

GetOptions(
  'idSite=s'          => \$idSite,
  'token=s'           => \$token,
  'mode=s'            => \$mode,
  'timeout=i'         => \$timeout,
  'retries=i'         => \$retries,
  'no-extended!'      => \$no_extended,
  'verbose|v+'        => \$verbose,
  'help|h'            => \$help,

  # alarms (hérité v7)
  'warning:s'         => \$warn,
  'critical:s'        => \$crit,

  # alarm-by-name
  'filter-name=s'     => \$filter_name,
  'filter-attr=s'     => \$filter_attr,
  'attr-equals=s'     => \$attr_equals,
  'case-sensitive!'   => \$case_sensitive,
  'require-unique!'   => \$require_unique,
  'allow-multiple!'   => \$allow_multiple,
  'status-policy=s'   => \$status_policy,
) or print_help();

print_help() if $help;
$mode    ||= 'alarms';
$timeout ||= 10;
$retries = defined $retries ? $retries : 2;

if (!$idSite || !$token) {
  exitProgram(UNKNOWN, "UNKNOWN: missing --idSite and/or --token", "", "");
}

# Defaults alarm-by-name
$status_policy   ||= 'binary';
$require_unique  = 1 if !defined $require_unique;
$require_unique  = 0 if $allow_multiple;  # --allow-multiple > --require-unique
if (defined $filter_attr && defined $attr_equals) {
  exitProgram(UNKNOWN, "UNKNOWN: options incompatibles --filter-attr et --attr-equals", "", "");
}

# thresholds normalization (alarms mode)
$warn = _normalize_threshold($warn);
$crit = _normalize_threshold($crit);

# -------------------------
# HTTP client (hérité v7)
# -------------------------
my $ua = LWP::UserAgent->new(
  agent      => "centreon-vrm/1.6",
  timeout    => $timeout,
  ssl_opts   => { SSL_verify_mode => 1, verify_hostname => 1 },
  env_proxy  => 0,
);

sub do_request {
  my ($url, $method) = @_;
  my $attempt = 0;
  my $backoff = 0.5;
  while (1) {
    $attempt++;
    my $req = HTTP::Request->new($method => $url);
    $req->header('Content-Type'    => 'application/json');
    $req->header('X-Authorization' => "Token $token");
    print STDERR "[DEBUG] $method $url (try $attempt)\n" if $verbose;
    my $res = $ua->request($req);
    if ($res->is_success) {
      return $res->decoded_content;
    }
    my $code = $res->code;
    my $retry_after = $res->header('Retry-After');
    if (($code == 429 || ($code >= 500 && $code <= 599)) && $attempt <= ($retries + 1)) {
      my $sleep_s = ($retry_after && $retry_after =~ /^\d+$/) ? $retry_after : $backoff;
      print STDERR "[DEBUG] HTTP $code, retry in ${sleep_s}s\n" if $verbose;
      sleep($sleep_s);
      $backoff *= 2;
      next;
    }
    exitProgram(CRITICAL, "CRITICAL: HTTP $code - " . $res->status_line, "", $res->decoded_content);
  }
}

# -------------------------
# JSON helpers
# -------------------------
sub parse_json {
  my ($body) = @_;
  my $json;
  eval { $json = decode_json($body); 1 }
    or exitProgram(UNKNOWN, "UNKNOWN: invalid JSON response", "", $body);
  return $json;
}

sub extract_alarms_array {
  my ($json) = @_;
  return [] unless ref($json) eq 'HASH';
  return $json->{alarms}  if ref($json->{alarms})  eq 'ARRAY';
  return $json->{records} if ref($json->{records}) eq 'ARRAY';
  return [];
}

# -------------------------
# MODE: alarms (hérité v7, avec --warning/--critical)
# -------------------------
if ($mode eq 'alarms') {
  my $url  = "https://vrmapi.victronenergy.com/v2/installations/$idSite/alarms";
  my $json = parse_json(do_request($url, 'GET'));
  my $arr  = extract_alarms_array($json);

  my $active = 0;
  foreach my $a (@$arr) {
    next unless ref($a) eq 'HASH' && ref($a->{meta_info}) eq 'HASH';
    $active++ if $a->{meta_info}->{alarm_active};
  }

  my ($status, $label);
  if (defined $crit && $active >= $crit) {
    ($status, $label) = (CRITICAL, "CRITICAL");
  } elsif (defined $warn && $active >= $warn) {
    ($status, $label) = (WARNING, "WARNING");
  } else {
    ($status, $label) = ($active > 0 ? (CRITICAL, "CRITICAL") : (OK, "OK"));
  }

  my $short = "$label: $active alarme(s) active(s) sur l'installation $idSite";
  my $perf  = "'active_alarms'=$active;;;;";

  my $long = "";
  if (!$no_extended && $verbose) {
    my @lines;
    my $i=1;
    foreach my $a (@$arr) {
      next unless ref($a) eq 'HASH' && ref($a->{meta_info}) eq 'HASH';
      my $mi = $a->{meta_info};
      push @lines, sprintf("#%d %s | %s | active=%s | status=%s",
                           $i++,
                           $mi->{name} // '',
                           $mi->{dataAttribute} // '',
                           ($mi->{alarm_active} ? 'true' : 'false'),
                           $mi->{status} // '');
    }
    $long = join("\n", @lines) . "\n";
  }

  exitProgram($status, $short, $perf, $long);
}

# -------------------------
# MODE: alarm-config (hérité v7)
# -------------------------
elsif ($mode eq 'alarm-config') {
  my $url  = "https://vrmapi.victronenergy.com/v2/installations/$idSite/alarms";
  my $json = parse_json(do_request($url, 'GET'));
  my $arr  = extract_alarms_array($json);

  my ($configured,$active) = (0,0);
  my @lines;
  my ($v_val,$soc_val);

  foreach my $a (@$arr) {
    next unless ref($a) eq 'HASH';
    $configured++;
    my $mi   = $a->{meta_info} // {};
    my $name = $mi->{name};
    my $attr = $mi->{dataAttribute};
    my $stat = $mi->{status};
    my $act  = $mi->{alarm_active} ? 1 : 0;
    $active += $act;

    my ($low,$lowHys,$high,$highHys) =
      ($a->{lowAlarm}//'n/a', $a->{lowAlarmHysteresis}//'n/a',
       $a->{highAlarm}//'n/a', $a->{highAlarmHysteresis}//'n/a');

    if (!$no_extended) {
      push @lines, sprintf("- %s | %s: low=%s, lowHyst=%s, high=%s, highHyst=%s, active=%s, status=%s",
                           ($name//''), ($attr//''), $low, $lowHys, $high, $highHys,
                           ($act ? 'true' : 'false'), ($stat//''));
    }

    my ($val, $u) = _parse_value_unit($stat);
    $v_val   = $val if (defined $val && defined $attr && $attr =~ /voltage/i);
    $soc_val = $val if (defined $val && defined $attr && $attr =~ /soc|state\s*of\s*charge/i);
  }

  my $label  = $active>0 ? "WARNING" : "OK";
  my $status = $active>0 ? WARNING   : OK;
  my $short  = "$label: $configured alarme(s) configurée(s), $active active(s) sur l'installation $idSite";

  my $perf = "";
  $perf .= "'battery.voltage'=$v_val" ."V;;;;"           if defined $v_val;
  $perf .= " 'battery.soc.percent'=$soc_val"."%;;;0;100" if defined $soc_val;

  my $long = "";
  if (!$no_extended) {
    $long = @lines ? (join("\n", @lines)."\n") : "Aucune alarme configurée.\n";
  }
  exitProgram($status,$short,$perf,$long);
}

# -------------------------
# MODE: alarm-by-name (NOUVEAU v8.1 avec double-filtre)
# -------------------------
elsif ($mode eq 'alarm-by-name') {
  if (!defined $filter_name || $filter_name eq '') {
    exitProgram(UNKNOWN, "UNKNOWN: --filter-name est obligatoire en mode alarm-by-name", "", "");
  }

  my $url  = "https://vrmapi.victronenergy.com/v2/installations/$idSite/alarms";
  my $json = parse_json(do_request($url, 'GET'));
  my $arr  = extract_alarms_array($json);

  my $re_name = $case_sensitive ? qr/$filter_name/ : qr/$filter_name/i;

  my @matches;
  foreach my $a (@$arr) {
    next unless ref($a) eq 'HASH' && ref($a->{meta_info}) eq 'HASH';
    my $mi   = $a->{meta_info};
    my $name = $mi->{name} // '';
    my $attr = $mi->{dataAttribute} // '';
    next unless ($name =~ $re_name);

    # Appliquer le filtre d'attribut si fourni
    if (defined $filter_attr && $filter_attr ne '') {
      my $re_attr = $case_sensitive ? qr/$filter_attr/ : qr/$filter_attr/i;
      next unless ($attr =~ $re_attr);
    }
    if (defined $attr_equals && $attr_equals ne '') {
      if ($case_sensitive) { next unless ($attr eq $attr_equals); }
      else                 { next unless (lc($attr) eq lc($attr_equals)); }
    }
    push @matches, $a;
  }

  if (!@matches) {
    my $hint = "Vérifie --filter-name et --filter-attr/--attr-equals.";
    exitProgram(UNKNOWN, "UNKNOWN: aucune alarme ne correspond ($hint)", "", "");
  }

  if ($require_unique && @matches > 1) {
    my $names = join(", ", map { $_->{meta_info}->{name} // '' } @matches);
    my $attrs = join(", ", map { $_->{meta_info}->{dataAttribute} // '' } @matches);
    exitProgram(UNKNOWN,
      "UNKNOWN: plusieurs alarmes correspondent à '$filter_name' ".
      "(utilise --filter-attr ou --attr-equals, ou --allow-multiple). ".
      "Noms: $names | Attrs: $attrs",
      "", "");
  }

  # Evaluation statut
  my $actives = 0;
  my $worst   = OK;
  my @lines;

  foreach my $a (@matches) {
    my $mi    = $a->{meta_info} // {};
    my $name  = $mi->{name} // '';
    my $attr  = $mi->{dataAttribute} // '';
    my $stat  = $mi->{status} // '';
    my $active= $mi->{alarm_active} ? 1 : 0;
    $actives += $active;

    my $st = OK;
    if ($status_policy eq 'enum') {
      if ($stat =~ /alarm/i)   { $st = CRITICAL; }
      elsif ($stat =~ /warn/i) { $st = WARNING;  }
      else                     { $st = OK;       }
    } else { # binary
      $st = $active ? CRITICAL : OK;
    }
    $worst = $st if $st > $worst;

    push @lines, sprintf("%s | %s | active=%s | status=%s",
                         $name, $attr, ($active?'true':'false'), $stat);
  }

  my ($label) = $worst==CRITICAL ? "CRITICAL" : $worst==WARNING ? "WARNING" : "OK";
  my $nb = scalar @matches;

  my $short;
  my $perf = "";
  if ($require_unique) {
    my $name = $matches[0]{meta_info}{name} // '';
    my $attr = $matches[0]{meta_info}{dataAttribute} // '';
    my $act  = $matches[0]{meta_info}{alarm_active} ? 1 : 0;
    my $stat = $matches[0]{meta_info}{status} // '';
    $short = sprintf("%s: alarme '%s' [%s] %s (status=%s) sur l'installation %s",
                     $label, $name, $attr, ($act?'ACTIVE':'inactive'), $stat, $idSite);
    my $lbl  = _safe_label($name);
    my $albl = _safe_label($attr);
    $perf = "'alarm_active[$lbl][$albl]'=$act;;;;";
  } else {
    my $fa = defined($filter_attr) ? $filter_attr : (defined($attr_equals) ? $attr_equals : '');
    my $sel = $fa ne '' ? "'$filter_name' & '$fa'" : "'$filter_name'";
    $short = sprintf("%s: %d alarme(s) matchent %s (actives=%d) sur l'installation %s",
                     $label, $nb, $sel, $actives, $idSite);
    $perf = "'matched_alarms'=$nb;;;; 'active_matched'=$actives;;;;";
  }

  my $long = "";
  if (!$no_extended) {
    $long = join("\n", @lines) . "\n";
  }

  exitProgram($worst, $short, $perf, $long);
}

# -------------------------
# MODE inconnu
# -------------------------
else {
  exitProgram(UNKNOWN, "UNKNOWN: mode non supporté '$mode'", "");
}
``
