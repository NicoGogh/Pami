#
# Copyright 2016 Centreon (http://www.centreon.com/)
#
# Centreon is a full-fledged industry-strength solution that meets
# the needs in IT infrastructure and application monitoring for
# service performance.
#
# Licensed under the Apache License, Version 2.0 (the "License");
# you may not use this file except in compliance with the License.
# You may obtain a copy of the License at
#
#     http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License.
#

package optnc::sql::mpbn::generic;

use base qw(optnc::sql::base);

use strict;
use warnings;

sub new {
    my ($class, %options) = @_;
    my $self = $class->SUPER::new(package => __PACKAGE__, %options);
    bless $self, $class;
    
    $self->{version} = '1.0';
    $options{options}->add_options(arguments =>
                                {
                                "csv:s"    => { name => 'csv', default => '/var/lib/centreon/statistics/MPBN/GLPI-Gestion_des_Flux_MPBN.csv' },
                                });
    
    return $self;
}

sub check_options {
    my ($self, %options) = @_;
    $self->SUPER::check_options(%options);
    
    if (!defined($self->{option_results}->{extra_options}->{kpi}) || $self->{option_results}->{extra_options}->{kpi} eq '') {
        $self->{output}->add_option_msg(short_msg => 'Please set --extra-option="kpi=value"');
        $self->{output}->option_exit();
    }
}

sub do {
    my ($self, %options) = @_;
    
    my $hosts = $self->use_file(kpi => $self->{option_results}->{extra_options}->{kpi}, csv => $self->{option_results}->{csv});
    my ($traffic_in, $traffic_out) = (0, 0);

    foreach my $host (keys %$hosts) {
        foreach (@{$hosts->{$host}}) {
            my $result = $self->get_current_perfdata(host_name => $host, service_description => $_, metric_name => 'traffic_%', return_type => 1);
            foreach my $label (keys %$result) {
                if ($label =~ /;traffic_in/) {
                    $traffic_in += $result->{$label};
                } elsif ($label =~ /;traffic_out/) {
                    $traffic_out += $result->{$label};
                }
            }
        }
    }
    
    my ($traffic_in_human, $traffic_in_unit) = $self->{perfdata}->change_bytes(value => $traffic_in, network => 1);
    my ($traffic_out_human, $traffic_out_unit) = $self->{perfdata}->change_bytes(value => $traffic_out, network => 1);
    
    $self->{output}->output_add(severity => 'OK',
                                short_msg => sprintf("Traffic In: %.2f %s/s", $traffic_in_human, $traffic_in_unit));
    $self->{output}->output_add(severity => 'OK',
                                short_msg => sprintf("Traffic Out: %.2f %s/s", $traffic_out_human, $traffic_out_unit));

    $self->{output}->perfdata_add(label => 'traffic_in', unit => 'b/s',
                                  value => int($traffic_in),
                                  warning => $self->{perfdata}->get_perfdata_for_output(label => 'warning'),
                                  critical => $self->{perfdata}->get_perfdata_for_output(label => 'critical'),
                                  min => 0);
    $self->{output}->perfdata_add(label => 'traffic_out', unit => 'b/s',
                                  value => int($traffic_out),
                                  warning => $self->{perfdata}->get_perfdata_for_output(label => 'warning'),
                                  critical => $self->{perfdata}->get_perfdata_for_output(label => 'critical'),
                                  min => 0);
}

1;

__END__

=head1 MODE

Check mpbn traffic generic.

=over 8

=item B<--extra-option>

Example --extra-option="kpi=Trafic-GGSN"

=back

=cut
