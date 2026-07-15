package process::plugin;

use strict;
use warnings;
use base qw(centreon::plugins::script_snmp);

sub new {
    my ($class, %options) = @_;
    my $self = $class->SUPER::new(package => __PACKAGE__, %options);
    bless $self, $class;

    $self->{version} = '0.1';
    %{$self->{modes}} = (
                         'cluster'              => 'process::mode::cluster',
                         );

    return $self;
}

1;

__END__

=head1 PLUGIN DESCRIPTION

Check number of processes running on local and distant hosts.

=cut

