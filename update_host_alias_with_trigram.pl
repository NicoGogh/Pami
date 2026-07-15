#!/usr/bin/perl

use strict;
use warnings;
use Getopt::Long;

my $centreon_cmd = "/usr/share/centreon/bin/centreon";
my $username = 'clapi';
my $password = 'Kwb1R$JAla2k';
my $debug;
my $dry_run;

GetOptions(
    'debug'    => \$debug,
    'dry-run'  => \$dry_run,
);

# Exécuter la commande CLAPI pour récupérer les hôtes
my $clapi_output = qx($centreon_cmd -u '$username' -p '$password' -o HOST -a show);
my @lines = split /\n/, $clapi_output;

foreach my $line (@lines) {
    chomp $line;
    print "[ALIVE] Ligne lue\n" if $debug;
    print "[DEBUG] Ligne brute : $line\n" if $debug;

    my @fields = split(/;/, $line);
    next unless @fields >= 3;

    my ($id, $name, $alias) = @fields[0..2];
    next if $name eq 'name';

    my $trig = extract_trigram($name);
    print "[DEBUG] Champs trouvés : $id | $name | $alias | trigram: " . ($trig // '-') . "\n" if $debug;

    next unless defined $trig;
    next if $alias =~ /\@$trig\b/;

    my $new_alias = $alias . " \@$trig";
    print "[INFO] Mise à jour: $name -> $new_alias\n";

    if (!$dry_run) {
        my $cmd = "$centreon_cmd -u '$username' -p '$password' -o HOST -a setparam -v '$name;alias;$new_alias'";
        system($cmd) == 0 or warn "[ERREUR] Échec commande CLAPI: $cmd\n";

    }
}

sub extract_trigram {
    my $name = shift;

    return $1 if $name =~ /^BAT\-TEC\-([A-Z0-9]{2,4})/;
    return $1 if $name =~ /^BSC\-([A-Z0-9]{2,4})/;
    return $2 if $name =~ /^RAD\-RBS\-(?:SIU|DUW|DUS|BB)?-?([A-Z0-9]{2,4})$/;
    return $1 if $name =~ /^RAD\-RBS\-([A-Z0-9]{2,4})/;
    return $2 if $name =~ /^(NRC|ACM|ORI|LTK)\-RED\-([A-Z0-9]{2,4})/;
    return $1 if $name =~ /^SC\-SG\-([A-Z0-9]{2,4})/;
    return $1 if $name =~ /^1353NM-PFE-([A-Z0-9]{2,4})\b/;
    return $1 if $name =~ /^7210-MXP_([A-Z0-9]{2,4})-/;
    return $1 if $name =~ /^HC4-[A-Z0-9\-]+[_-]([A-Z0-9]{2,4})\b/;
    return $1 if $name =~ /^VHF-[^-]+(?:-[^_]+)?[_-]([A-Z0-9]{2,4})\b/;
    return $1 if $name =~ /FM\-CREABOX.*\_([A-Z0-9]{2,4})/;
    return $1 if $name =~ /FM\-SRV\-NC.*\_([A-Z0-9]{2,4})/;
    return $1 if $name =~ /FM\-SW\-([A-Z0-9]{2,4})\-SEC/;
    return $1 if $name =~ /FM\-SW\-([A-Z0-9]{2,4})/;
    return $1 if $name =~ /FM.*[_-]([A-Z0-9]{2,4})\b/;
    return $1 if $name =~ /ISAM\-73.*\-([A-Z0-9]{2,4})\_/;
    return $1 if $name =~ /OLT\-FX.*\-([A-Z0-9]{2,4})\_/;
    return $1 if $name =~ /SWI\-SUP\-AC\-([A-Z0-9]{2,4})/;
    return $1 if $name =~ /^GBE\-A2200\-([A-Z0-9]{2,4})\_\d{2}/;
    return $1 if $name =~ /^GBE\-A4100\-([A-Z0-9]{2,4})\_\d{2}/;
    return $1 if $name =~ /^WDM\-PSS\-([A-Z0-9]{2,4})\-R\-1/;
    return $1 if $name =~ /^WDM\-PSS\-T\-([A-Z0-9]{2,4})\-1/;

    return undef;
}
