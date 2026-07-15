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
######################################
#
# /usr/lib64/nagios/plugins/centreon-plugins/centreon_plugins.pl --plugin=opt::hc4::plugin --mode=optr_classe_s_irr --hostname=localhost
# --warning=0:50000 --critical=0:1000
#
#  CLASSE  S
#
#           IRR =         1
#  IOP=  0  INE =         0 INR =       220 INT =         0
#  IOP=  1  INE =      2119 INR =      2119 INT =         0
#  IOP=  3  INE =      4160 INR =      3246 INT =         0
#  IOP=  4  INE =         0 INR =         0 INT =         0
#  IOP=  5  INE =     38795 INR =     33809 INT =         0
#  IOP=  8  INE =         0 INR =         0 INT =         0
#  IOP= 13  INE =         0 INR =         0 INT =         0
#  IOP= 16  INE =         0 INR =         0 INT =         0
#  IOP= 17  INE =     13970 INR =     13970 INT =         0
#  IOP= 18  INE =       532 INR =       532 INT =         0
#  IOP= 24  INE =     97914 INR =     53156 INT =         0
#  IOP= 25  INE =     36611 INR =     31814 INT =         0
#  IOP= 26  INE =      4776 INR =      4952 INT =         0
#  IOP= 29  INE =         0 INR =         0 INT =         0
#  IOP= 37  INE =         0 INR =         0 INT =         0
#
######################################
package hc4::mode::optr_classe_s_irr;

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
                                  "file:s"                  => { name => 'file' },
                                  # "kpi:s"                   => { name => 'kpi' },
                                  "warning:s"               => { name => 'warning' },
                                  "critical:s"              => { name => 'critical' },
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
    
    if (!defined($self->{option_results}->{file})) {
       $self->{output}->add_option_msg(short_msg => "Need to specify a HC4 CLASSE_S file.");
       $self->{output}->option_exit(); 
    }
}

sub run {
    my ($self, %options) = @_;

    ##### custom ##########
    my $filepath = "/var/lib/centreon/statistics/HC4/";
    my $file	= $self->{option_results}->{file};
    # my $file = "HC4-OPTR-CLASSE_S.sta";
    my $kpi		= "IRR";
	my %metrics;
	my $msg;
	my $exit;

	$metrics{'Regex_IRR'}	= '^\s+IRR\s=\s+(\d+)';
	$metrics{'Unit'}	= 'msg';
	$metrics{'Max'}		= '';

	###### Traitement du fichier ##########

	open(FILE, "<", $filepath.$file) or die "Cannot open file:".$filepath.$file." - ".$!;
	    while (my $row = <FILE>) {
	    chomp $row;

        # regex match: IRR
	    if( $row =~ m/\b$kpi\b/ ) {
            my ($irr) = $row =~ qr/$metrics{'Regex_IRR'}/;
            $metrics{'Kpi'}		= $kpi;
            $metrics{'IRR'}		= $irr;
	    }
	  
    }

    ###### Traitement standard #######

    # missing KPI
    if (!defined($metrics{'IRR'})) {
         $self->{output}->output_add(severity => 'warning', short_msg => sprintf("KPI '%s' is %s", $kpi, 'not present'));
         # $self->{output}->output_add(severity => 'OK', short_msg => sprintf("KPI '%s' is %s", $kpi, 'not present'));
    } else {
        $msg = sprintf("%s: %s (%s)", $kpi, $metrics{'IRR'}, $metrics{'Unit'});
    
        $self->{output}->perfdata_add(
                                label => 'irr',
                                unit => $metrics{'Unit'},
                                value => $metrics{'IRR'},
                                warning => $self->{perfdata}->get_perfdata_for_output(label => 'warning'),
                                critical => $self->{perfdata}->get_perfdata_for_output(label => 'critical'),
                                min => 0,
                                max => $metrics{'Max'}
                              );
        $exit = $self->{perfdata}->threshold_check(value => $metrics{'IRR'},
                            threshold => [ 
                                { label => 'critical', exit_litteral => 'critical' }, 
                                { label => 'warning', exit_litteral => 'warning' }
                            ]);
    }
    $self->{output}->output_add(severity => $exit, short_msg => $msg);
    $self->{output}->display();
    $self->{output}->exit();
}

1;

__END__

=head1 MODE

Check IRR traffic for OPTR_CLASSE_S.

=over 8

=item B<--warning>

Threshold warning.

=item B<--critical>

Threshold critical.

=back

=cut
