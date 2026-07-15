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

package optnc::sql::allot::motraffic;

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
    
    my $sms = $self->get_current_perfdata(host_name => 'MMG-V4', service_description => 'Traffic MMG MO OPT_ALLOT', metric_name => 'InMO') -
        $self->get_current_perfdata(host_name => 'MMG-V4', service_description => 'Traffic MMG MO OPT_ALLOT', metric_name => 'OutMOOK') +
        $self->get_current_perfdata(host_name => 'MMG-V4', service_description => 'Traffic MMG MO OPT_ALLOT', metric_name => 'OutMOKO');

    my $exit = $self->{perfdata}->threshold_check(value => $sms, 
                                                  threshold => [ { label => 'critical', exit_litteral => 'critical' }, { label => 'warning', exit_litteral => 'warning' } ]);
    $self->{output}->output_add(severity => $exit,
                                short_msg => sprintf("Traffic diff : %s SMS", $sms));    

    $self->{output}->perfdata_add(label => 'value', unit => 'SMS',
                                  value => $sms,
                                  warning => $self->{perfdata}->get_perfdata_for_output(label => 'warning'),
                                  critical => $self->{perfdata}->get_perfdata_for_output(label => 'critical'),
                                  min => 0);
}

1;

__END__

=head1 MODE

Check Allot MO traffic diff.

=over 8

=item B<--warning>

Threshold warning.

=item B<--critical>

Threshold critical.

=back

=cut
