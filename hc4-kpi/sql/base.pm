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

package sql::base;

use base qw(centreon::plugins::mode);

use strict;
use warnings;

sub new {
    my ($class, %options) = @_;
    my $self = $class->SUPER::new(package => __PACKAGE__, %options);
    bless $self, $class;
    
    $self->{version} = '1.0';
    $options{options}->add_options(arguments =>
                                {
                                  "database:s"          => { name => 'database' },
                                  "warning:s"           => { name => 'warning' },
                                  "critical:s"          => { name => 'critical' },
                                  "extra-option:s%"     => { name => 'extra_options' },
                                });

    return $self;
}

sub check_options {
    my ($self, %options) = @_;
    $self->SUPER::init(%options);
    
    if (($self->{perfdata}->threshold_validate(label => 'warning', value => $self->{option_results}->{warning})) == 0) {
        $self->{output}->add_option_msg(short_msg => "Wrong warning threshold '" . $self->{option_results}->{warning} . "'.");
        $self->{output}->option_exit();
    }
    if (($self->{perfdata}->threshold_validate(label => 'critical', value => $self->{option_results}->{critical})) == 0) {
        $self->{output}->add_option_msg(short_msg => "Wrong critical threshold '" . $self->{option_results}->{critical} . "'.");
        $self->{output}->option_exit();
    }
    if (!defined($self->{option_results}->{database}) || $self->{option_results}->{database} eq '') {
        $self->{option_results}->{database} = 'centreon_storage';
    }
}

sub use_file {
    my ($self, %options) = @_;
    
    my $document = do {
        local $/ = undef;
        if (!open my $fh, "<", $options{csv}) {
            $self->{output}->add_option_msg(short_msg => "Could not open file '$options{csv}': $!");
            $self->{output}->option_exit();
        } 
        <$fh>;
    };
    if ($document !~ /^$options{kpi};(.*?)\n/mi) {
        $self->{output}->add_option_msg(short_msg => "Cannot find kpi '$options{kpi}' in file '$options{csv}'");
        $self->{output}->option_exit();
    }
    
    my $hosts = {};
    foreach (split /\|/, $1) {
        my ($host, $pvc) = split /=/;
        # Po3/1.[2213,2250]
        if ($pvc =~ /Po(.*?)\.\[(.*?)\]$/) {
            my ($port, $vlans) = ('Po_' . $1, $2);
            foreach my $vlan (split /,/, $vlans) {
                $hosts->{$host} = [] if (!defined($hosts->{$host}));
                push @{$hosts->{$host}}, "Trafic-" . $port . "-Vlan_" . $vlan;
            } 
        } elsif ($pvc =~ /Po(\d+\/\d+)$/ ) { # Po2/16
            my $port = 'Po_' . $1;
            $hosts->{$host} = [] if (!defined($hosts->{$host}));
            push @{$hosts->{$host}}, 'Trafic-' . $port . '-tow%';
        }
    }
    return $hosts;
}

sub get_current_perfdata {
    my ($self, %options) = @_;
    my $return_type = defined($options{return_type}) && $options{return_type} == 1 ? 1 : 0;
    
    my @filters = ();
    my $results = {};
    foreach (('host_name', 'service_description', 'metric_name')) {
        if (defined($options{$_})) {
            push @filters, "$_ LIKE '$options{$_}'";
        }
    }
    
    # Need to set one filter mandatory. Otherwise the request crashed
    my $query = "SELECT host_name, service_description, metric_name, current_value FROM $self->{option_results}->{database}.index_data, $self->{option_results}->{database}.metrics WHERE " . join(" AND ", @filters) . " AND index_data.id = metrics.index_id";
    $self->{sql}->query(query => $query);
    while ((my $row = $self->{sql}->fetchrow_hashref())) {
        $results->{$row->{host_name} . ';' . $row->{service_description} . ';' . $row->{metric_name}} = $row->{current_value}; 
    }
    
    if ($return_type == 1) {
        return $results;
    }
    
    my @values = values(%$results);
    return scalar(@values) > 0 ? pop(@values) : 0;
}

sub run {
    my ($self, %options) = @_;
    $self->{sql} = $options{sql};
    $self->{sql}->connect();
    
    if (!$self->can('do')) {
        $self->{output}->output_add(severity => 'OK',
                                    short_msg => "Please set the 'do' method.");
        $self->{output}->display();
        $self->{output}->exit();
    }
    $self->do(%options);
    $self->{output}->display();
    $self->{output}->exit();
}

1;

__END__

=head1 MODE

Base template to use.

=over 8

=back

=cut
