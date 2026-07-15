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
# /usr/lib64/nagios/plugins/centreon_plugins.pl --plugin=opt::hc4::plugin --mode=optr_classe_r --hostname=localhost
#						--file=HC4-OPTR-CLASSE_R.sta --kpi='URA=2,RPA' --warning='0:11,0:10' --critical='0:11,0:10
#
#  CLASSE  R 
# 
#  URA=  1  RPA =        92 RRA =         0 RAA =       101           RPD =       450 RRD =         0 RAD =       450
#  URA=  2  RPA =        10 RRA =         0 RAA =        10           RPD =        15 RRD =         0 RAD =        15
#  URA=  3  RPA =        26 RRA =         0 RAA =        26           RPD =        54 RRD =         0 RAD =        54
#  URA=  4  RPA =        19 RRA =         0 RAA =        22           RPD =        97 RRD =         0 RAD =        97
#  URA=  5  RPA =         9 RRA =         0 RAA =        14           RPD =       180 RRD =         0 RAD =       180
#  URA=  6  RPA =       155 RRA =         0 RAA =       161           RPD =       312 RRD =         0 RAD =       312
#  URA=  7  RPA =        87 RRA =         0 RAA =        92           RPD =       169 RRD =         0 RAD =       169
#  URA=  8  RPA =        88 RRA =         0 RAA =        93           RPD =       324 RRD =         0 RAD =       324
#  URA=  9  RPA =       103 RRA =         0 RAA =       114           RPD =       262 RRD =         0 RAD =       262
##		...
#		  CX       RPX =         0 RRX =         0 
#  URA=  1  RCPD=        46 RCPA=        30 RPES=       184
#   
#           RPUD=       277 RPRD=         0 RPUA=       107 
#           RPRA=         0 
#    CN  0  RCSD=        10 RCSA=         2 RSES=        60 
#           RSUD=        26 RSRD=         0 RSUA=        11 
#           RSRA=         0 
#    CN  1  RCSD=         8 RCSA=         8 RSES=        60 
#           RSUD=        40 RSRD=         0 RSUA=        18 
#           RSRA=         0 
#		...
#
######################################
package hc4::mode::optr_classe_r;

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

    ($self->{warn_rpa}, $self->{warn_rra}, $self->{warn_raa}, $self->{warn_rpd}, $self->{warn_rrd}, $self->{warn_rad}) = split /,/, $self->{option_results}->{warning};
    ($self->{crit_rpa}, $self->{crit_rra}, $self->{crit_raa}, $self->{crit_rpd}, $self->{crit_rrd}, $self->{crit_rad}) = split /,/, $self->{option_results}->{critical};

    if (($self->{perfdata}->threshold_validate(label => 'warn_rpa', value => $self->{warn_rpa})) == 0) {
       $self->{output}->add_option_msg(short_msg => "Wrong warning threshold '" . $self->{warn_rpa} . "'.");
       $self->{output}->option_exit();
    }
    if (($self->{perfdata}->threshold_validate(label => 'warn_rra', value => $self->{warn_rra})) == 0) {
       $self->{output}->add_option_msg(short_msg => "Wrong warning threshold '" . $self->{warn_rra} . "'.");
       $self->{output}->option_exit();
    }
    if (($self->{perfdata}->threshold_validate(label => 'warn_raa', value => $self->{warn_raa})) == 0) {
       $self->{output}->add_option_msg(short_msg => "Wrong warning threshold '" . $self->{warn_raa} . "'.");
       $self->{output}->option_exit();
    }
	if (($self->{perfdata}->threshold_validate(label => 'warn_rpd', value => $self->{warn_rpd})) == 0) {
       $self->{output}->add_option_msg(short_msg => "Wrong warning threshold '" . $self->{warn_rpd} . "'.");
       $self->{output}->option_exit();
    }
    if (($self->{perfdata}->threshold_validate(label => 'warn_rrd', value => $self->{warn_rrd})) == 0) {
       $self->{output}->add_option_msg(short_msg => "Wrong warning threshold '" . $self->{warn_rrd} . "'.");
       $self->{output}->option_exit();
    }
    if (($self->{perfdata}->threshold_validate(label => 'warn_rad', value => $self->{warn_rad})) == 0) {
       $self->{output}->add_option_msg(short_msg => "Wrong warning threshold '" . $self->{warn_rad} . "'.");
       $self->{output}->option_exit();
    }
	
    if (($self->{perfdata}->threshold_validate(label => 'crit_rpa', value => $self->{crit_rpa})) == 0) {
       $self->{output}->add_option_msg(short_msg => "Wrong warning threshold '" . $self->{crit_rpa} . "'.");
       $self->{output}->option_exit();
    }
    if (($self->{perfdata}->threshold_validate(label => 'crit_rra', value => $self->{crit_rra})) == 0) {
       $self->{output}->add_option_msg(short_msg => "Wrong warning threshold '" . $self->{crit_rra} . "'.");
       $self->{output}->option_exit();
    }
    if (($self->{perfdata}->threshold_validate(label => 'crit_raa', value => $self->{crit_raa})) == 0) {
       $self->{output}->add_option_msg(short_msg => "Wrong warning threshold '" . $self->{crit_raa} . "'.");
       $self->{output}->option_exit();
    }
    if (($self->{perfdata}->threshold_validate(label => 'crit_rpd', value => $self->{crit_rpd})) == 0) {
       $self->{output}->add_option_msg(short_msg => "Wrong warning threshold '" . $self->{crit_rpd} . "'.");
       $self->{output}->option_exit();
    }
    if (($self->{perfdata}->threshold_validate(label => 'crit_rrd', value => $self->{crit_rrd})) == 0) {
       $self->{output}->add_option_msg(short_msg => "Wrong warning threshold '" . $self->{crit_rrd} . "'.");
       $self->{output}->option_exit();
    }
    if (($self->{perfdata}->threshold_validate(label => 'crit_rad', value => $self->{crit_rad})) == 0) {
       $self->{output}->add_option_msg(short_msg => "Wrong warning threshold '" . $self->{crit_rad} . "'.");
       $self->{output}->option_exit();
    }
	
    if (!defined($self->{option_results}->{file})) {
       $self->{output}->add_option_msg(short_msg => "Need to specify a HC4 CLASSE_S file.");
       $self->{output}->option_exit(); 
    }
	if (!defined($self->{option_results}->{kpi})) {
       $self->{output}->add_option_msg(short_msg => "Need to specify a kpi.");
       $self->{output}->option_exit();
	}
    #if (($self->{perfdata}->threshold_validate(label => 'warning', value => $self->{option_results}->{warning})) == 0) {
    #   $self->{output}->add_option_msg(short_msg => "Wrong warning threshold '" . $self->{option_results}->{warning} . "'.");
    #   $self->{output}->option_exit();
    #}
    #if (($self->{perfdata}->threshold_validate(label => 'critical', value => $self->{option_results}->{critical})) == 0) {
    #   $self->{output}->add_option_msg(short_msg => "Wrong critical threshold '" . $self->{option_results}->{critical} . "'.");
    #   $self->{output}->option_exit();
    #}
    
}

sub run {
    my ($self, %options) = @_;

    ##### custom ##########
    my $filepath = "/var/lib/centreon/statistics/HC4/";
    my $file	= $self->{option_results}->{file};
    my ($kpi, $extra_kpi) = split /,/, $self->{option_results}->{kpi};	#--kpi='URA=2,RPA'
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

	#$metrics{'Regex'}		= '^  URA=  1  RPA =        92 RRA =         0 RAA =       101           RPD =       450 RRD =         0 RAD =       450';
	$metrics{'Regex'}		= '^\s+URA=\s+\d+\s+RPA\s=\s+(\d+)\sRRA\s=\s+(\d+)\sRAA\s=\s+(\d+)\s+RPD\s=\s+(\d+)\sRRD\s=\s+(\d+)\sRAD\s=\s+(\d+)';
	$metrics{'Regex_IRR'}	= '^\s+IRR\s=\s+(\d+)';
	$metrics{'Unit'}		= 'app';
	$metrics{'Max'}			= '';

	###### Traitement du fichier ##########

	open(FILE, "<", $filepath.$file) or die "Cannot open file:".$filepath.$file." - ".$!;
	  while (my $row = <FILE>) {
	  chomp $row;
	  #print $row."\n";

	  if( $row =~ qr/$kpi_regex\s+$extra_kpi/ ) {
	    #print $row."\n";
		#regex match:   '  IOP=  3  INE =      4340 INR =      3406 INT =         0'
		# or
		# regex match: IRR

		
		if ( $kpi =~ /IRR/ ) {
	      my ($irr) = $row =~ qr/$metrics{'Regex_IRR'}/;
		  $metrics{'Kpi'}		= $kpi;
		  $metrics{'IRR'}		= $irr;
		  #print "IRR: ".$irr."\n";	 
		
		} else {
		  my ($rpa, $rra, $raa, $rpd, $rrd, $rad) = $row =~ qr/$metrics{'Regex'}/;
		  #print "KPI: ".$value.".\n";
		  
		  $metrics{'Kpi'}		= $kpi;
		  $metrics{'RPA'}		= $rpa;
		  $metrics{'RRA'}		= $rra;
		  $metrics{'RAA'}		= $raa;
		  $metrics{'RPD'}		= $rpd;
		  $metrics{'RRD'}		= $rrd;
		  $metrics{'RAD'}		= $rad;

		  #$metrics{'INT'}	= $int;
		
		}
	  
	  }
	  
    }
	
	#foreach (sort keys %metrics) {
	#  print $_."=".$metrics{$_}."\n";
	#}

    ###### Traitement standard #######

    if ( !defined($metrics{'RPA'}) && !defined($metrics{'RRA'}) ) {
         #$self->{output}->output_add(severity => 'CRITICAL', short_msg => sprintf("KPI '%s' is %s", $kpi, 'not present'));
         $self->{output}->output_add(severity => 'OK', short_msg => sprintf("KPI '%s' is %s", $kpi, 'not present'));

    } else {

	if( $kpi eq 'IRR' ) {
		$msg = sprintf("%s: %s (%s)", $kpi, $metrics{'IRR'}, $metrics{'Unit'});
	
	    $self->{output}->perfdata_add(
								label => 'irr',
								unit => $metrics{'Unit'},
								value => $metrics{'IRR'},
								warning => $self->{perfdata}->get_perfdata_for_output(label => 'warn_irr'),
								critical => $self->{perfdata}->get_perfdata_for_output(label => 'crit_irr'),
								min => 0,
								max => $metrics{'Max'}
							  );
		$exit = $self->{perfdata}->threshold_check(value => $metrics{'IRR'},
							threshold => [ 
								{ label => 'crit_irr', exit_litteral => 'critical' }, 
								{ label => 'warn_irr', exit_litteral => 'warning' }
							]);
							
	} else {
	
	$msg = sprintf("%s - %s:%s (%s), %s:%s (%s), %s:%s (%s), %s:%s (%s), %s:%s (%s), %s:%s (%s)", 
					$kpi,
					'RPA', $metrics{'RPA'}, $metrics{'Unit'},
					'RRA', $metrics{'RRA'}, $metrics{'Unit'},
					'RAA', $metrics{'RAA'}, $metrics{'Unit'},
					'RPD', $metrics{'RPD'}, $metrics{'Unit'},
					'RRD', $metrics{'RRD'}, $metrics{'Unit'},
					'RAD', $metrics{'RAD'}, $metrics{'Unit'}
					);
		
    $self->{output}->perfdata_add(
								label => 'rpa',
								unit => $metrics{'Unit'},
								value => $metrics{'RPA'},
								warning => $self->{perfdata}->get_perfdata_for_output(label => 'warn_rpa'),
								critical => $self->{perfdata}->get_perfdata_for_output(label => 'crit_rpa'),
								min => 0,
								max => $metrics{'Max'}
							  );

	$self->{output}->perfdata_add(
								label => 'rra',
								unit => $metrics{'Unit'},
								value => $metrics{'RRA'},
								warning => $self->{perfdata}->get_perfdata_for_output(label => 'warn_rra'),
								critical => $self->{perfdata}->get_perfdata_for_output(label => 'crit_rra'),
								min => 0,
								max => $metrics{'Max'}
							  );

	$self->{output}->perfdata_add(
								label => 'raa',
								unit => $metrics{'Unit'},
								value => $metrics{'RAA'},
								warning => $self->{perfdata}->get_perfdata_for_output(label => 'warn_raa'),
								critical => $self->{perfdata}->get_perfdata_for_output(label => 'crit_raa'),
								min => 0,
								max => $metrics{'Max'}
							  );

    $self->{output}->perfdata_add(
								label => 'rpd',
								unit => $metrics{'Unit'},
								value => $metrics{'RPD'},
								warning => $self->{perfdata}->get_perfdata_for_output(label => 'warn_rpd'),
								critical => $self->{perfdata}->get_perfdata_for_output(label => 'crit_rpd'),
								min => 0,
								max => $metrics{'Max'}
							  );

	$self->{output}->perfdata_add(
								label => 'rrd',
								unit => $metrics{'Unit'},
								value => $metrics{'RRD'},
								warning => $self->{perfdata}->get_perfdata_for_output(label => 'warn_rrd'),
								critical => $self->{perfdata}->get_perfdata_for_output(label => 'crit_rrd'),
								min => 0,
								max => $metrics{'Max'}
							  );

	$self->{output}->perfdata_add(
								label => 'rad',
								unit => $metrics{'Unit'},
								value => $metrics{'RAD'},
								warning => $self->{perfdata}->get_perfdata_for_output(label => 'warn_rad'),
								critical => $self->{perfdata}->get_perfdata_for_output(label => 'crit_rad'),
								min => 0,
								max => $metrics{'Max'}
							  );							  
    my $exit1 = $self->{perfdata}->threshold_check(value => $metrics{'RPA'},
							threshold => [ 
								{ label => 'crit_rpa', exit_litteral => 'critical' }, 
								{ label => 'warn_rpa', exit_litteral => 'warning' }
							]);

    my $exit2 = $self->{perfdata}->threshold_check(value => $metrics{'RRA'},
							threshold => [ 
								{ label => 'crit_rra', exit_litteral => 'critical' }, 
								{ label => 'warn_rra', exit_litteral => 'warning' }
							]);

    my $exit3 = $self->{perfdata}->threshold_check(value => $metrics{'RAA'},
							threshold => [ 
								{ label => 'crit_raa', exit_litteral => 'critical' }, 
								{ label => 'warn_raa', exit_litteral => 'warning' }
							]);
    my $exit4 = $self->{perfdata}->threshold_check(value => $metrics{'RPD'},
							threshold => [ 
								{ label => 'crit_rpd', exit_litteral => 'critical' }, 
								{ label => 'warn_rpd', exit_litteral => 'warning' }
							]);

    my $exit5 = $self->{perfdata}->threshold_check(value => $metrics{'RRD'},
							threshold => [ 
								{ label => 'crit_rrd', exit_litteral => 'critical' }, 
								{ label => 'warn_rrd', exit_litteral => 'warning' }
							]);

    my $exit6 = $self->{perfdata}->threshold_check(value => $metrics{'RAD'},
							threshold => [ 
								{ label => 'crit_rad', exit_litteral => 'critical' }, 
								{ label => 'warn_rad', exit_litteral => 'warning' }
							]);							
    $exit = $self->{output}->get_most_critical(status => [ $exit1, $exit2, $exit3, $exit4, $exit5, $exit6 ]);

}
}
    $self->{output}->output_add(severity => $exit, short_msg => $msg);
    $self->{output}->display();
    $self->{output}->exit();

}

1;

__END__

=head1 MODE

Check a value in a CSV file.

=over 8

=item B<--oid>

Check CSV file.

=item B<--warning>

Threshold warning.

=item B<--critical>

Threshold critical.

=back

=cut
