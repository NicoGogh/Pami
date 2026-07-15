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

package optnc::sql::edge::throughputdl;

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
                                "cell:s"    => { name => 'cell' },
                                });
    
    return $self;
}

sub check_options {
    my ($self, %options) = @_;
    $self->SUPER::check_options(%options);
    
    if (!defined($self->{option_results}->{cell}) || $self->{option_results}->{cell} eq '') {
        $self->{output}->add_option_msg(short_msg => "Please set cell option");
        $self->{output}->option_exit();
    }
}

sub do {
    my ($self, %options) = @_;
    
    my $edge_throughput = 0;
    my $result = $self->get_current_perfdata(host_name => 'BSC-PK5-09-C', service_description => 'CELLQOSEG.' . $self->{option_results}->{cell}, return_type => 1);
    
    my $edge_dl_calcul = $result->{'BSC-PK5-09-C;CELLQOSEG.' . $self->{option_results}->{cell} . ';DLBGEGDATA'} +
        $result->{'BSC-PK5-09-C;CELLQOSEG.' . $self->{option_results}->{cell} . ';DLTHP1EGDATA'} +
        $result->{'BSC-PK5-09-C;CELLQOSEG.' . $self->{option_results}->{cell} . ';DLTHP2EGDATA'} +
        $result->{'BSC-PK5-09-C;CELLQOSEG.' . $self->{option_results}->{cell} . ';DLTHP3EGDATA'};
    if ($edge_dl_calcul != 0) {
        $edge_throughput = (
            $result->{'BSC-PK5-09-C;CELLQOSEG.' . $self->{option_results}->{cell} . ';DLBGEGTHR'} +
            $result->{'BSC-PK5-09-C;CELLQOSEG.' . $self->{option_results}->{cell} . ';DLTHP1EGTHR'} +
            $result->{'BSC-PK5-09-C;CELLQOSEG.' . $self->{option_results}->{cell} . ';DLTHP2EGTHR'} +
            $result->{'BSC-PK5-09-C;CELLQOSEG.' . $self->{option_results}->{cell} . ';DLTHP3EGTHR'}
        ) 
        / (
            $result->{'BSC-PK5-09-C;CELLQOSEG.' . $self->{option_results}->{cell} . ';DLBGEGDATA'} +
            $result->{'BSC-PK5-09-C;CELLQOSEG.' . $self->{option_results}->{cell} . ';DLTHP1EGDATA'} +
            $result->{'BSC-PK5-09-C;CELLQOSEG.' . $self->{option_results}->{cell} . ';DLTHP2EGDATA'} +
            $result->{'BSC-PK5-09-C;CELLQOSEG.' . $self->{option_results}->{cell} . ';DLTHP3EGDATA'}
        );
    }
    
    $self->{output}->output_add(severity => 'OK',
                                short_msg => sprintf("EDGE Troughput DL : %.2f Kbps", $edge_throughput));    

    $self->{output}->perfdata_add(label => 'Edge_throughput', unit => 'Kbps',
                                  value => sprintf("%.2f", $edge_throughput),
                                  warning => $self->{perfdata}->get_perfdata_for_output(label => 'warning'),
                                  critical => $self->{perfdata}->get_perfdata_for_output(label => 'critical'),
                                  min => 0);
}

1;

__END__

=head1 MODE

Check Edge Throughput DL.

=over 8

=item B<--warning>

Threshold warning.

=item B<--critical>

Threshold critical.

=item B<--cell>

Set the cell (required).

=back

=cut
