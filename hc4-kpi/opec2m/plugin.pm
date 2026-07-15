#!/usr/bin/perl -w

package opec2m::plugin;

use strict;
use warnings;
use base qw(centreon::plugins::script_simple);

sub new {
    my ($class, %options) = @_;
    my $self = $class->SUPER::new(package => __PACKAGE__, %options);
    bless $self, $class;

    $self->{version} = '0.1';
    %{$self->{modes}} = (
                         'single'      => 'opec2m::mode::single',
                         'cluster'     => 'opec2m::mode::cluster',
                         'encours'     => 'opec2m::mode::encours',
                         );

    return $self;
}

1;

__END__

=head1 PLUGIN DESCRIPTION

Check OPEC traffic.

=cut
