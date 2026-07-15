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

package optnc::sql::rf::trafficixtec;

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
                                });
    
    return $self;
}

sub check_options {
    my ($self, %options) = @_;
    $self->SUPER::check_options(%options);
}

sub do {
    my ($self, %options) = @_;
    
    my $result = $self->get_current_perfdata(host_name => 'RF-KPI', service_description => 'KPI TEC - TRAFIC %', metric_name => 'traffic_%', return_type => 1);
    
    
    my $kpi_in = $result->{'RF-KPI;KPI TEC - TRAFIC EQUINIX SYDNEY;traffic_in'} +
        $result->{'RF-KPI;KPI TEC - TRAFIC PIPE SYDNEY;traffic_in'};
    my $kpi_out = $result->{'RF-KPI;KPI TEC - TRAFIC EQUINIX SYDNEY;traffic_out'} +
        $result->{'RF-KPI;KPI TEC - TRAFIC PIPE SYDNEY;traffic_out'};
    my $kpi_limit = 9000000000;
    my $kpi_in_percent = $kpi_in * 100 / $kpi_limit;
    my $kpi_out_percent = $kpi_out * 100 / $kpi_limit;

    my ($kpi_in_human, $kpi_in_unit) = $self->{perfdata}->change_bytes(value => $kpi_in, network => 1);
    my ($kpi_out_human, $kpi_out_unit) = $self->{perfdata}->change_bytes(value => $kpi_out, network => 1);
    
    my $exit = $self->{perfdata}->threshold_check(value => $kpi_in_percent,
                                                  threshold => [ { label => 'critical', exit_litteral => 'critical' }, { label => 'warning', exit_litteral => 'warning' } ]);
    $self->{output}->output_add(severity => $exit,
                                short_msg => sprintf("Traffic In: %.2f %s/s", $kpi_in_human, $kpi_in_unit));
    
    $exit = $self->{perfdata}->threshold_check(value => $kpi_out_percent,
                                               threshold => [ { label => 'critical', exit_litteral => 'critical' }, { label => 'warning', exit_litteral => 'warning' } ]);
    $self->{output}->output_add(severity => $exit,
                                short_msg => sprintf("Traffic Out: %.2f %s/s", $kpi_out_human, $kpi_out_unit));

    $self->{output}->perfdata_add(label => 'traffic_in', unit => 'b/s',
                                  value => $kpi_in,
                                  warning => $self->{perfdata}->get_perfdata_for_output(label => 'warning'),
                                  critical => $self->{perfdata}->get_perfdata_for_output(label => 'critical'),
                                  min => 0, max => $kpi_limit);
    $self->{output}->perfdata_add(label => 'traffic_out', unit => 'b/s',
                                  value => $kpi_out,
                                  warning => $self->{perfdata}->get_perfdata_for_output(label => 'warning'),
                                  critical => $self->{perfdata}->get_perfdata_for_output(label => 'critical'),
                                  min => 0, max => $kpi_limit);
    $self->{output}->perfdata_add(label => 'traffic_limit', unit => 'b/s',
                                  value => $kpi_limit);
}

1;

__END__

=head1 MODE

Check RF Traffic IX.

=over 8

=item B<--warning>

Threshold warning.

=item B<--critical>

Threshold critical.

=back

=cut
