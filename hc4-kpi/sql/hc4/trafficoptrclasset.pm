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

package sql::hc4::trafficoptrclasset;

use base qw(sql::base);

use strict;
use warnings;

sub new {
    my ($class, %options) = @_;
    my $self = $class->SUPER::new(package => __PACKAGE__, %options);
    bless $self, $class;

    $self->{version} = '1.0';
    $options{options}->add_options(arguments =>
                                {
                                    "label:s"    => { name => 'label' },
                                    "warnings:s"    => { name => 'warnings' },
                                    "criticals:s"    => { name => 'criticals' },
                                });

    return $self;
}

sub check_options {
    my ($self, %options) = @_;
    $self->SUPER::check_options(%options);

    $self->{classes} = [];
    if (defined($self->{option_results}->{extra_options}) && defined($self->{option_results}->{extra_options}->{class})) {
        push @{$self->{classes}}, split /,/, $self->{option_results}->{extra_options}->{class};
    }

    ($self->{warn_A}, $self->{warn_D}, $self->{warn_I}, $self->{warn_T}) = split /,/, $self->{option_results}->{warnings};
    ($self->{crit_A}, $self->{crit_D}, $self->{crit_I}, $self->{crit_T}) = split /,/, $self->{option_results}->{criticals};

    # WARNING A,D,I,T
    if (($self->{perfdata}->threshold_validate(label => 'warn_A', value => $self->{warn_A})) == 0) {
       $self->{output}->add_option_msg(short_msg => "Wrong warning (A) threshold '" . $self->{warn_A} . "'.");
       $self->{output}->option_exit();
    }
    if (($self->{perfdata}->threshold_validate(label => 'warn_D', value => $self->{warn_D})) == 0) {
       $self->{output}->add_option_msg(short_msg => "Wrong warning (D) threshold '" . $self->{warn_D} . "'.");
       $self->{output}->option_exit();
    }
    if (($self->{perfdata}->threshold_validate(label => 'warn_I', value => $self->{warn_I})) == 0) {
       $self->{output}->add_option_msg(short_msg => "Wrong warning (I) threshold '" . $self->{warn_I} . "'.");
       $self->{output}->option_exit();
    }
    if (($self->{perfdata}->threshold_validate(label => 'warn_T', value => $self->{warn_T})) == 0) {
       $self->{output}->add_option_msg(short_msg => "Wrong warning (T) threshold '" . $self->{warn_T} . "'.");
       $self->{output}->option_exit();
    }

    # CRITICAL A,D,I,T
    if (($self->{perfdata}->threshold_validate(label => 'crit_A', value => $self->{crit_A})) == 0) {
       $self->{output}->add_option_msg(short_msg => "Wrong critical (A) threshold '" . $self->{crit_A} . "'.");
       $self->{output}->option_exit();
    }
    if (($self->{perfdata}->threshold_validate(label => 'crit_D', value => $self->{crit_D})) == 0) {
       $self->{output}->add_option_msg(short_msg => "Wrong critical (D) threshold '" . $self->{crit_D} . "'.");
       $self->{output}->option_exit();
    }
    if (($self->{perfdata}->threshold_validate(label => 'crit_I', value => $self->{crit_I})) == 0) {
       $self->{output}->add_option_msg(short_msg => "Wrong critical (I) threshold '" . $self->{crit_I} . "'.");
       $self->{output}->option_exit();
    }
    if (($self->{perfdata}->threshold_validate(label => 'crit_T', value => $self->{crit_T})) == 0) {
       $self->{output}->add_option_msg(short_msg => "Wrong critical (T) threshold '" . $self->{crit_T} . "'.");
       $self->{output}->option_exit();
    }
}

sub do {
    my ($self, %options) = @_;

    my ($kpi_a, $kpi_d, $kpi_i, $kpi_t) = (0, 0, 0, 0);
    my $result = $self->get_current_perfdata(host_name => 'HC4-KPI', service_description => 'Traffic-OPTR-CLASSE_T-%', return_type => 1);
    my $exit;

    foreach (@{$self->{classes}}) {
        $kpi_a += $result->{'HC4-KPI;Traffic-OPTR-CLASSE_T-' . $_ . ';A'};
        $kpi_d += $result->{'HC4-KPI;Traffic-OPTR-CLASSE_T-' . $_ . ';D'};
        $kpi_i += $result->{'HC4-KPI;Traffic-OPTR-CLASSE_T-' . $_ . ';I'};
        $kpi_t += $result->{'HC4-KPI;Traffic-OPTR-CLASSE_T-' . $_ . ';T'};
    }


    $self->{output}->perfdata_add(label => 'A', unit => 'app',
                                  value => $kpi_a,
                                  warning => $self->{perfdata}->get_perfdata_for_output(label => 'warn_A'),
                                  critical => $self->{perfdata}->get_perfdata_for_output(label => 'crit_A'),
                                  min => 0);
    $self->{output}->perfdata_add(label => 'D', unit => 'app',
                                  value => $kpi_d,
                                  warning => $self->{perfdata}->get_perfdata_for_output(label => 'warn_D'),
                                  critical => $self->{perfdata}->get_perfdata_for_output(label => 'crit_D'),
                                  min => 0);
    $self->{output}->perfdata_add(label => 'I', unit => 'app',
                                  value => $kpi_i,
                                  warning => $self->{perfdata}->get_perfdata_for_output(label => 'warn_I'),
                                  critical => $self->{perfdata}->get_perfdata_for_output(label => 'crit_I'),
                                  min => 0);
    $self->{output}->perfdata_add(label => 'T', unit => 'app',
                                  value => $kpi_t,
                                  warning => $self->{perfdata}->get_perfdata_for_output(label => 'warn_T'),
                                  critical => $self->{perfdata}->get_perfdata_for_output(label => 'crit_T'),
                                  min => 0);

    my $exit_A = $self->{perfdata}->threshold_check(value => $kpi_a,
                                              threshold => [ { label => 'crit_A', exit_litteral => 'critical' }, { label => 'warn_A', exit_litteral => 'warning' } ]);
    my $exit_D = $self->{perfdata}->threshold_check(value => $kpi_d,
                                              threshold => [ { label => 'crit_D', exit_litteral => 'critical' }, { label => 'warn_D', exit_litteral => 'warning' } ]);
    my $exit_I = $self->{perfdata}->threshold_check(value => $kpi_i,
                                              threshold => [ { label => 'crit_I', exit_litteral => 'critical' }, { label => 'warn_I', exit_litteral => 'warning' } ]);
    my $exit_T = $self->{perfdata}->threshold_check(value => $kpi_t,
                                              threshold => [ { label => 'crit_T', exit_litteral => 'critical' }, { label => 'warn_T', exit_litteral => 'warning' } ]);

    $exit = $self->{output}->get_most_critical(status => [ $exit_A, $exit_D, $exit_I, $exit_T ]);

    $self->{output}->output_add(severity => $exit,
                                short_msg => sprintf($self->{option_results}->{label}." - A:%d app, D: %d app, I:%d app, T: %d app",
                                                    $kpi_a, $kpi_d, $kpi_i, $kpi_t));
}

1;

__END__

=head1 MODE

Check HC4 Optr classet.

=over 8

=item B<--extra-option>

Example --extra-option="class=T32,T36"

=back

=cut
