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
# /usr/lib64/nagios/plugins/centreon-plugins/centreon_plugins.pl --plugin=opt::hc4::plugin --mode=optr_classe_s --hostname=localhost
#	 --file=HC4-OPTR-CLASSE_S.sta --kpi=trafic_total --warning=0:50000 --critical=0:1000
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
package hc4::mode::optr_classe_s;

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
                                  "kpi:s"                   => { name => 'kpi' },
                                  "warning:s"               => { name => 'warning' },
                                  "critical:s"              => { name => 'critical' },
                                });

    return $self;
}

sub check_options {
    my ($self, %options) = @_;
    $self->SUPER::init(%options);

    #($self->{warn_ine}, $self->{warn_inr}, $self->{warn_int}) = split /,/, $self->{option_results}->{warning};
    #($self->{crit_ine}, $self->{crit_inr}, $self->{crit_int}) = split /,/, $self->{option_results}->{critical};
    # split warning and critical values on ',' since first value refers to INE and second value refers to INR
    ($self->{warn_ine}, $self->{warn_inr}) = split /,/, $self->{option_results}->{warning};
    ($self->{crit_ine}, $self->{crit_inr}) = split /,/, $self->{option_results}->{critical};

    if (($self->{perfdata}->threshold_validate(label => 'warn_ine', value => $self->{warn_ine})) == 0) {
       $self->{output}->add_option_msg(short_msg => "Wrong warning threshold '" . $self->{warn_ine} . "'.");
       $self->{output}->option_exit();
    }
    if (($self->{perfdata}->threshold_validate(label => 'warn_inr', value => $self->{warn_inr})) == 0) {
       $self->{output}->add_option_msg(short_msg => "Wrong warning threshold '" . $self->{warn_inr} . "'.");
       $self->{output}->option_exit();
    }
    #if (($self->{perfdata}->threshold_validate(label => 'warn_int', value => $self->{warn_int})) == 0) {
    #   $self->{output}->add_option_msg(short_msg => "Wrong warning threshold '" . $self->{warn_int} . "'.");
    #   $self->{output}->option_exit();
    #}
	
    if (($self->{perfdata}->threshold_validate(label => 'crit_ine', value => $self->{crit_ine})) == 0) {
       $self->{output}->add_option_msg(short_msg => "Wrong warning threshold '" . $self->{crit_ine} . "'.");
       $self->{output}->option_exit();
    }
    if (($self->{perfdata}->threshold_validate(label => 'crit_inr', value => $self->{crit_inr})) == 0) {
       $self->{output}->add_option_msg(short_msg => "Wrong warning threshold '" . $self->{crit_inr} . "'.");
       $self->{output}->option_exit();
    }
    #if (($self->{perfdata}->threshold_validate(label => 'crit_int', value => $self->{crit_int})) == 0) {
    #   $self->{output}->add_option_msg(short_msg => "Wrong warning threshold '" . $self->{crit_int} . "'.");
    #   $self->{output}->option_exit();
    #}
    
    if (!defined($self->{option_results}->{file})) {
       $self->{output}->add_option_msg(short_msg => "Need to specify a HC4 CLASSE_S file.");
       $self->{output}->option_exit(); 
    }
	
	if (!defined($self->{option_results}->{kpi})) {
       $self->{output}->add_option_msg(short_msg => "Need to specify a kpi.");
       $self->{output}->option_exit(); 
    }
}

sub run {
    my ($self, %options) = @_;

    ##### custom ##########
    my $filepath = "/var/lib/centreon/statistics/HC4/";
    my $file	= $self->{option_results}->{file};
    # my $file = "HC4-OPTR-CLASSE_S.sta";
    my $kpi		= $self->{option_results}->{kpi};
	my %metrics;
	my $kpi_regex;
	my $msg;
	my $exit;
	
	$kpi_regex = $kpi;
	if( length($kpi_regex) == 5 ) {
		substr($kpi_regex, 4, 0) = '  ';
	} elsif( length($kpi_regex) == 6 ) {
		substr($kpi_regex, 4, 0) = ' ';
	}

	$metrics{'Regex'}		= '^\s+IOP=\s+\d+\s+INE\s=\s+(\d+|\*)\sINR\s=\s+(\d+|\*)\sINT\s=\s+(\d+|\*)';
	$metrics{'Unit'}	= 'msg';
	$metrics{'Max'}		= '';

	###### Traitement du fichier ##########

	open(FILE, "<", $filepath.$file) or die "Cannot open file:".$filepath.$file." - ".$!;
	    while (my $row = <FILE>) {
	    chomp $row;

        #regex match:   '  IOP=  3  INE =      4340 INR =      3406 INT =         0'
	    if( $row =~ m/\b$kpi_regex\b/ ) {
  		    #my ($ine, $inr, $int) = $row =~ qr/$metrics{'Regex'}/;
		    my ($ine, $inr) = $row =~ qr/$metrics{'Regex'}/;
		    $metrics{'Kpi'}		= $kpi;
		    $metrics{'INE'}		= $ine;
		    $metrics{'INR'}		= $inr;
		    #$metrics{'INT'}	= $int;
	    }
    }

    ###### Traitement standard #######

    # missing KPI
    if ( !defined($metrics{'INR'}) && !defined($metrics{'INE'})) {
         $self->{output}->output_add(severity => 'warning', short_msg => sprintf("KPI '%s' is %s", $kpi, 'not present'));
         # $self->{output}->output_add(severity => 'OK', short_msg => sprintf("KPI '%s' is %s", $kpi, 'not present'));
    } else {
    
        my $exit_miss = 'ok';
        my $perf_ine;
        my $perf_inr;
        
        # value *
        if ($metrics{'INE'} && $metrics{'INE'} eq '*') {
            $metrics{'INE'} = 'VALEUR *';
            $perf_ine = 0;
            $exit_miss = 'warning';
        } else {
            $perf_ine = $metrics{'INE'};
        }
        
        # value *
        if ($metrics{'INR'} && $metrics{'INR'} eq '*') {
            $metrics{'INR'} = 'VALEUR *';
            $perf_inr = 0;
            $exit_miss = 'warning';
        } else {
            $perf_inr = $metrics{'INR'};
        }
        
        $msg = sprintf("%s - %s:%s (%s), %s:%s (%s)", $kpi, 'INE', $metrics{'INE'}, $metrics{'Unit'}, 'INR', $metrics{'INR'}, $metrics{'Unit'});
            
        $self->{output}->perfdata_add(
                                    label => 'ine',
                                    unit => $metrics{'Unit'},
                                    value => $perf_ine,
                                    warning => $self->{perfdata}->get_perfdata_for_output(label => 'warn_ine'),
                                    critical => $self->{perfdata}->get_perfdata_for_output(label => 'crit_ine'),
                                    min => 0,
                                    max => $metrics{'Max'}
                                  );

        $self->{output}->perfdata_add(
                                    label => 'inr',
                                    unit => $metrics{'Unit'},
                                    value => $perf_inr,
                                    warning => $self->{perfdata}->get_perfdata_for_output(label => 'warn_inr'),
                                    critical => $self->{perfdata}->get_perfdata_for_output(label => 'crit_inr'),
                                    min => 0,
                                    max => $metrics{'Max'}
                                  );
                                  
        my $exit1 = $self->{perfdata}->threshold_check(value => $perf_ine,
                                threshold => [ 
                                    { label => 'crit_ine', exit_litteral => 'critical' }, 
                                    { label => 'warn_ine', exit_litteral => 'warning' }
                                ]);

        my $exit2 = $self->{perfdata}->threshold_check(value => $perf_inr,
                                threshold => [ 
                                    { label => 'crit_inr', exit_litteral => 'critical' }, 
                                    { label => 'warn_inr', exit_litteral => 'warning' }
                                ]);
                                
        $exit = $self->{output}->get_most_critical(status => [ $exit1, $exit2, $exit_miss ]);
    }
    $self->{output}->output_add(severity => $exit, short_msg => $msg);
    $self->{output}->display();
    $self->{output}->exit();
}

1;

__END__

=head1 MODE

Check IOP traffic for OPTR_CLASSE_S.

=over 8

=item B<--warning>

Threshold warning.

=item B<--critical>

Threshold critical.

=back

=cut
