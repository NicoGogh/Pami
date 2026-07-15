package MyUtils;

use strict;
use warnings;
use Getopt::Long;
use FindBin;
use Exporter 'import';

our @EXPORT_OK = qw(
    getCommonOptions
    getCommonOptionsHelp
    renameOptionsWithUnderscores
    exitProgram
    OK
    WARNING
    CRITICAL
    UNKNOWN
);

use constant {
    OK   => 0,
    WARNING   => 1,
    CRITICAL  => 2,
    UNKNOWN  => 3,
};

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
sub exitProgram {
    my ($code, $message) = @_;
    print $message."\n";
    exit $code;
}

sub getCommonOptions {
    my ($specificOptions) = @_;
    my $options = {};
    my $getOptError = GetOptions(
        $options,
        "help",
        "host=s",
        "snmp-version=s",
        "snmp-community=s",
        "security-level=s",
        "snmp-username=s",
        "authpassphrase=s",
        "authprotocol=s",
        "privpassword=s",
        "privprotocol=s",
        "snmp-timeout=s",
        @$specificOptions
    );
    if (!$getOptError) {
        exitProgram(UNKNOWN, "Unknown option(s) or invalid values are specified. Check option --help");
    }
    renameOptionsWithUnderscores($options);
    if (!defined($options->{host})  || !defined($options->{snmp_version})) {
        exitProgram(UNKNOWN, "Missing mandatory options");
    }

    if ($options->{snmp_version} ne "2c" && $options->{snmp_version} ne "3") {
        exitProgram(UNKNOWN, "Option --snmp-version must be 2c or 3");
    }
    if (defined $options->{snmp_timeout} && $options->{snmp_timeout} !~ /^[1-9]\d*$/) {
        exitProgram(UNKNOWN, "Option --snmp-timeout must be a number (greater than 0)");
    }
    return $options;
}

sub getCommonOptionsHelp {
    return 
        "--help                Display this help message.\n".
        "--host <host>                 (mandatory) IP address of host.\n".
        "--snmp-version <version>      (mandatory) SNMP version.\n".
        "--snmp-community <community>  SNMP community for SNMP v2.\n".
        "--security-level <level>      Security level for SNMP v3 (noAuthPriv|AuthNoPriv|AuthPriv).\n".
        "--snmp-username <user>        User for SNMP v3.\n".
        "--authpassphrase <password>   Password for SNMP v3.\n".
        "--authprotocol                Authentication protocol for SNMP v3 (MD5|SHA).\n".
        "--privpassword <password>     Privacy password for SNMP v3.\n".
        "--privprotocol                Privacy protocol for SNMP v3 (DES|AES).\n";
}

1;