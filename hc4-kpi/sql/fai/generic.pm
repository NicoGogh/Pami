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

package optnc::sql::fai::generic;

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
                                "csv:s"         => { name => 'csv', default => '/var/lib/centreon/statistics/FAI/GLPI-Gestion_des_Flux_FAI.csv' },
                                "warnings:s"    => { name => 'warnings' },
                                "criticals:s"   => { name => 'criticals' },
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

    ( $self->{warning_in}, $self->{warning_out} ) = split /,/, $self->{option_results}->{warnings};
    ( $self->{critical_in}, $self->{critical_out} ) = split /,/, $self->{option_results}->{criticals};

    # WARNING in, out
    if (($self->{perfdata}->threshold_validate(label => 'warning_in', value => $self->{warning_in})) == 0) {
       $self->{output}->add_option_msg(short_msg => "Wrong warning (in) threshold '" . $self->{warning_in} . "'.");
       $self->{output}->option_exit();
    }
    if (($self->{perfdata}->threshold_validate(label => 'warning_out', value => $self->{warning_out})) == 0) {
       $self->{output}->add_option_msg(short_msg => "Wrong warning (out) threshold '" . $self->{warning_out} . "'.");
       $self->{output}->option_exit();
    }

    # CRITICAL in, out
    if (($self->{perfdata}->threshold_validate(label => 'critical_in', value => $self->{critical_in})) == 0) {
       $self->{output}->add_option_msg(short_msg => "Wrong critical (in) threshold '" . $self->{critical_in} . "'.");
       $self->{output}->option_exit();
    }
    if (($self->{perfdata}->threshold_validate(label => 'critical_out', value => $self->{critical_out})) == 0) {
       $self->{output}->add_option_msg(short_msg => "Wrong critical (out) threshold '" . $self->{critical_out} . "'.");
       $self->{output}->option_exit();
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

    # LIMIT=3
    my $content = $1;
    if ($content =~ /LIMIT=(.*)/) {
        $self->{limit_value} = $1;
    } else {
        $self->{limit_value} = 0;
   }

    my $hosts = {};
    foreach (split /\|/, $content) {
        my ($host, $pvc) = split /=/;
        next if (!defined($pvc));
        # Po3/1.[2213,2250]
        if ($pvc =~ /((?:Po|Te|Gi|Be).*?)\.\[(.*?)\]$/) {
            my ($port, $vlans) = ($1, $2);
            foreach my $vlan (split /,/, $vlans) {
                $hosts->{$host} = [] if (!defined($hosts->{$host}));
                push @{$hosts->{$host}}, "Trafic-RF--". $port . "." . $vlan . "-%";
            }

        } elsif ($pvc =~ /((?:Po|Te|Gi|Be)\d+.*)$/ ) { # Po2/16
            my $port = $1;
            $hosts->{$host} = [] if (!defined($hosts->{$host}));
            push @{$hosts->{$host}}, "Trafic-RF--" . $port . "-%";

        } elsif ($pvc =~ /(Vl\d+.*)$/ ) { # Vl927
            my $port = $1;
            $hosts->{$host} = [] if (!defined($hosts->{$host}));
            push @{$hosts->{$host}}, "Trafic-RF--" . $port . "-%";

        } elsif ($pvc !~ /LIMIT/ ) {
            $hosts->{$host} = [] if (!defined($hosts->{$host}));
            push @{$hosts->{$host}}, $pvc;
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
    my $query = "SELECT host_name, service_description, metric_name, current_value FROM $self->{option_results}->{database}.index_data, $self->{option_results}->{database}.metrics, $self->{option_results}->{database}.services WHERE " . join(" AND ", @filters) . " AND services.enabled = 1 AND index_data.id = metrics.index_id AND index_data.service_id = services.service_id";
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

sub do {
    my ($self, %options) = @_;
    my $hosts = $self->use_file(kpi => $self->{option_results}->{extra_options}->{kpi}, csv => $self->{option_results}->{csv});
    my ($traffic_in, $traffic_out, $traffic_limit) = (0, 0, $self->{limit_value} * 1000000000);

    foreach my $host (keys %$hosts) {
        foreach (@{$hosts->{$host}}) {
            my $result = $self->get_current_perfdata(host_name => $host, service_description => $_, metric_name => 'traffic_%', return_type => 1);
            foreach my $label (keys %$result) {
                if ($label =~ /;traffic_in/) {
                    if (defined($self->{option_results}->{extra_options}->{invert})) {
                        $traffic_out += $result->{$label};
                    } else {
                        $traffic_in += $result->{$label};
                    }
                } elsif ($label =~ /;traffic_out/) {
                    if (defined($self->{option_results}->{extra_options}->{invert})) {
                        $traffic_in += $result->{$label};
                    } else {
                        $traffic_out += $result->{$label};
                    }
                }
            }
        }
    }


    my $traffic_in_percent;
    my $traffic_out_percent;

    if ($traffic_limit > 0) {
	$traffic_in_percent = $traffic_in * 100 / $traffic_limit;
    	$traffic_out_percent = $traffic_out * 100 / $traffic_limit;
    } else {
        $traffic_in_percent = 0;
        $traffic_out_percent = 0;
    }

    my ($traffic_in_human, $traffic_in_unit) = $self->{perfdata}->change_bytes(value => $traffic_in, network => 1);
    my ($traffic_out_human, $traffic_out_unit) = $self->{perfdata}->change_bytes(value => $traffic_out, network => 1);
    my ($traffic_limit_human, $traffic_limit_unit) = $self->{perfdata}->change_bytes(value => $traffic_limit, network => 1);


    #############################
    # Perfdata
    
    if ($traffic_limit > 0) {
    
    $self->{output}->perfdata_add(label => 'traffic_in', unit => 'b/s',
                                  value => $traffic_in,
                                  warning => $self->{perfdata}->get_perfdata_for_output(label => 'warning_in'),
                                  critical => $self->{perfdata}->get_perfdata_for_output(label => 'critical_in'),
                                  min => 0, max => $traffic_limit);
    $self->{output}->perfdata_add(label => 'traffic_out', unit => 'b/s',
                                  value => $traffic_out,
                                  warning => $self->{perfdata}->get_perfdata_for_output(label => 'warning_out'),
                                  critical => $self->{perfdata}->get_perfdata_for_output(label => 'critical_out'),
                                  min => 0, max => $traffic_limit);
    $self->{output}->perfdata_add(label => 'traffic_limit', unit => 'b/s',
                                  value => $traffic_limit);
    } else {

    $self->{output}->perfdata_add(label => 'traffic_in', unit => 'b/s',
                                  value => $traffic_in);
    $self->{output}->perfdata_add(label => 'traffic_out', unit => 'b/s',
                                  value => $traffic_out);
    }
   

    #############################
    # Exit
    my $exit_in = $self->{perfdata}->threshold_check(value => $traffic_in_percent,
                                                  threshold => [
                                                                { label => 'critical_in', exit_litteral => 'critical' },
                                                                { label => 'warning_in', exit_litteral => 'warning' }
                                                               ]);
    my $exit_out = $self->{perfdata}->threshold_check(value => $traffic_out_percent,
                                                  threshold => [
                                                                { label => 'critical_out', exit_litteral => 'critical' },
                                                                { label => 'warning_out', exit_litteral => 'warning' }
                                                               ]);

    my $exit;
    
    if ($traffic_limit > 0) {
    	$exit = $self->{output}->get_most_critical(status => [ $exit_in, $exit_out ]);
    } else {
        $exit = 'OK';
    }

    #############################
    #Output
    $self->{output}->output_add(severity => $exit,
                                short_msg => sprintf("Traffic In: %.2f %s/s", $traffic_in_human, $traffic_in_unit));
    $self->{output}->output_add(severity => $exit,
                                short_msg => sprintf("Traffic Out: %.2f %s/s", $traffic_out_human, $traffic_out_unit));
    if ($traffic_limit > 0) {
    	$self->{output}->output_add(severity => 'OK',
                                	short_msg => sprintf("Limit: %.2f %s/s", $traffic_limit_human, $traffic_limit_unit));
    } else {
	$self->{output}->output_add(severity => 'OK',
                                        short_msg => sprintf("",));
    } 
   

#my    $size = keys %$hosts;	    
 #   $self->{output}->output_add(severity => 'OK',
  #                              short_msg => sprintf("Hosts: %s", $size));


}

1;

__END__

=head1 MODE

Checkpsm traffic generic.

=over 8

=item B<--extra-option>

Example --extra-option="kpi=Trafic-GGSN"

=back

=cut
