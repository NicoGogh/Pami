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
# /usr/lib64/nagios/plugins/centreon_plugins.pl --plugin=opt::hc4::plugin --mode=optr_classe_r_ura_agg --hostname=localhost
#						--file=HC4-OPTR-CLASSE_R.sta --kpi='URA=2,RCPD' --warning='0:11,0:10' --critical='0:11,0:10'
#
#  CLASSE  R 
# 
#  URA=  1  RPA =        92 RRA =         0 RAA =       101           RPD =       450 RRD =         0 RAD =       450
#  URA=  2  RPA =        10 RRA =         0 RAA =        10           RPD =        15 RRD =         0 RAD =        15
##		...
#		  CX       RPX =         0 RRX =         0 
#  URA=  1  RCPD=        46 RCPA=        30 RPES=       184 RPUD=       277 RPRD=         0 RPUA=       107 RPRA=         0 
#    CN  0  RCSD=        10 RCSA=         2 RSES=        60 RSUD=        26 RSRD=         0 RSUA=        11 RSRA=         0 
#    CN  1  RCSD=         8 RCSA=         8 RSES=        60 RSUD=        40 RSRD=         0 RSUA=        18 RSRA=         0 
#		...
#
######################################
package hc4::mode::optr_classe_r_ura_agg;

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

    ($self->{warn_rcpd}, $self->{warn_rcpa}, $self->{warn_rpes}, $self->{warn_rpud}, $self->{warn_rprd}, $self->{warn_rpua}, $self->{warn_rpra}) = split /,/, $self->{option_results}->{warning};
    ($self->{crit_rcpd}, $self->{crit_rcpa}, $self->{crit_rpes}, $self->{crit_rpud}, $self->{crit_rprd}, $self->{crit_rpua}, $self->{crit_rpra}) = split /,/, $self->{option_results}->{critical};

    if (($self->{perfdata}->threshold_validate(label => 'warn_rcpd', value => $self->{warn_rcpd})) == 0) {
       $self->{output}->add_option_msg(short_msg => "Wrong warning threshold '" . $self->{warn_rcpd} . "'.");
       $self->{output}->option_exit();
    }
    if (($self->{perfdata}->threshold_validate(label => 'warn_rcpa', value => $self->{warn_rcpa})) == 0) {
       $self->{output}->add_option_msg(short_msg => "Wrong warning threshold '" . $self->{warn_rcpa} . "'.");
       $self->{output}->option_exit();
    }
    if (($self->{perfdata}->threshold_validate(label => 'warn_rpes', value => $self->{warn_rpes})) == 0) {
       $self->{output}->add_option_msg(short_msg => "Wrong warning threshold '" . $self->{warn_rpes} . "'.");
       $self->{output}->option_exit();
    }
	if (($self->{perfdata}->threshold_validate(label => 'warn_rpud', value => $self->{warn_rpud})) == 0) {
       $self->{output}->add_option_msg(short_msg => "Wrong warning threshold '" . $self->{warn_rpud} . "'.");
       $self->{output}->option_exit();
    }
    if (($self->{perfdata}->threshold_validate(label => 'warn_rprd', value => $self->{warn_rprd})) == 0) {
       $self->{output}->add_option_msg(short_msg => "Wrong warning threshold '" . $self->{warn_rprd} . "'.");
       $self->{output}->option_exit();
    }
    if (($self->{perfdata}->threshold_validate(label => 'warn_rpua', value => $self->{warn_rpua})) == 0) {
       $self->{output}->add_option_msg(short_msg => "Wrong warning threshold '" . $self->{warn_rpua} . "'.");
       $self->{output}->option_exit();
    }
    if (($self->{perfdata}->threshold_validate(label => 'warn_rpra', value => $self->{warn_rpra})) == 0) {
       $self->{output}->add_option_msg(short_msg => "Wrong warning threshold '" . $self->{warn_rpra} . "'.");
       $self->{output}->option_exit();
    }
	
    if (($self->{perfdata}->threshold_validate(label => 'crit_rcpd', value => $self->{crit_rcpd})) == 0) {
       $self->{output}->add_option_msg(short_msg => "Wrong critical threshold '" . $self->{crit_rcpd} . "'.");
       $self->{output}->option_exit();
    }
    if (($self->{perfdata}->threshold_validate(label => 'crit_rcpa', value => $self->{crit_rcpa})) == 0) {
       $self->{output}->add_option_msg(short_msg => "Wrong critical threshold '" . $self->{crit_rcpa} . "'.");
       $self->{output}->option_exit();
    }
    if (($self->{perfdata}->threshold_validate(label => 'crit_rpes', value => $self->{crit_rpes})) == 0) {
       $self->{output}->add_option_msg(short_msg => "Wrong critical threshold '" . $self->{crit_rpes} . "'.");
       $self->{output}->option_exit();
    }
    if (($self->{perfdata}->threshold_validate(label => 'crit_rpud', value => $self->{crit_rpud})) == 0) {
       $self->{output}->add_option_msg(short_msg => "Wrong critical threshold '" . $self->{crit_rpud} . "'.");
       $self->{output}->option_exit();
    }
    if (($self->{perfdata}->threshold_validate(label => 'crit_rprd', value => $self->{crit_rprd})) == 0) {
       $self->{output}->add_option_msg(short_msg => "Wrong critical threshold '" . $self->{crit_rprd} . "'.");
       $self->{output}->option_exit();
    }
    if (($self->{perfdata}->threshold_validate(label => 'crit_rpua', value => $self->{crit_rpua})) == 0) {
       $self->{output}->add_option_msg(short_msg => "Wrong critical threshold '" . $self->{crit_rpua} . "'.");
       $self->{output}->option_exit();
    }
    if (($self->{perfdata}->threshold_validate(label => 'crit_rpra', value => $self->{crit_rpra})) == 0) {
       $self->{output}->add_option_msg(short_msg => "Wrong critical threshold '" . $self->{crit_rpra} . "'.");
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
    my ($kpi, $extra_kpi) = split /,/, $self->{option_results}->{kpi};	#--kpi='URA=2,RCPD'
	my %metrics;
	my $kpi_regex;
	my $msg;
	my $exit;
	
	$kpi_regex = $kpi;
	#print $kpi_regex."\n";
	if( length($kpi_regex) == 5 ) {
		substr($kpi_regex, 4, 0) = '  ';
	
	} elsif( length($kpi_regex) == 6 ) {
		substr($kpi_regex, 4, 0) = ' ';
	
	}
	#print $kpi_regex."\n";
	
	#$metrics{'Regex'}		= '  URA=  1  RCPD=        22 RCPA=        19 RPES=       184           RPUD=       155 RPRD=         0 RPUA=        59           RPRA=         0';
	$metrics{'Regex'}		= '^\s+URA=\s+\d+\s+RCPD=\s+(\d+)\sRCPA=\s+(\d+)\sRPES=\s+(\d+)\s+RPUD=\s+(\d+)\sRPRD=\s+(\d+)\sRPUA=\s+(\d+)\s+RPRA=\s+(\d+)';
	$metrics{'Unit'}		= 'app';
	$metrics{'Max'}			= '';

	###### Traitement du fichier ##########

	open(FILE, "<", $filepath.$file) or die "Cannot open file:".$filepath.$file." - ".$!;
	  while (my $row = <FILE>) {
	  chomp $row;
	  #print $row."\n";

	  if( $row =~ qr/$kpi_regex\s+$extra_kpi/ ) {
	    #print $row."\n";
	
		my ($rcpd, $rcpa, $rpes, $rpud, $rprd, $rpua, $rpra) = $row =~ qr/$metrics{'Regex'}/;
		#print "KPI: ".$value.".\n";
		
		$metrics{'Kpi'}			= $kpi;
		$metrics{'RCPD'}		= $rcpd;
		$metrics{'RCPA'}		= $rcpa;
		$metrics{'RPES'}		= $rpes;
		$metrics{'RPUD'}		= $rpud;
		$metrics{'RPRD'}		= $rprd;
		$metrics{'RPUA'}		= $rpua;
		$metrics{'RPRA'}		= $rpra;
	  
	  }
	  
    }
	
	#foreach (sort keys %metrics) {
	#  print $_."=".$metrics{$_}."\n";
	#}

    ###### Traitement standard #######

    if ( !defined($metrics{'RCPD'}) && !defined($metrics{'RCPA'}) ) {
         #$self->{output}->output_add(severity => 'CRITICAL', short_msg => sprintf("KPI '%s' is %s", $kpi, 'not present'));
         $self->{output}->output_add(severity => 'OK', short_msg => sprintf("KPI '%s' is %s", $kpi, 'not present'));

    } else {

	$msg = sprintf("%s - %s:%s (%s), %s:%s (%s), %s:%s (%s), %s:%s (%s), %s:%s (%s), %s:%s (%s), %s:%s (%s)", 
					$kpi,
					'RCPD', $metrics{'RCPD'}, $metrics{'Unit'},
					'RCPA', $metrics{'RCPA'}, $metrics{'Unit'},
					'RPES', $metrics{'RPES'}, $metrics{'Unit'},
					'RPUD', $metrics{'RPUD'}, $metrics{'Unit'},
					'RPRD', $metrics{'RPRD'}, $metrics{'Unit'},
					'RPUA', $metrics{'RPUA'}, $metrics{'Unit'},
					'RPRA', $metrics{'RPRA'}, $metrics{'Unit'}
					);
		
    $self->{output}->perfdata_add(
								label => 'rcpd',
								unit => $metrics{'Unit'},
								value => $metrics{'RCPD'},
								warning => $self->{perfdata}->get_perfdata_for_output(label => 'warn_rcpd'),
								critical => $self->{perfdata}->get_perfdata_for_output(label => 'crit_rcpd'),
								min => 0,
								max => $metrics{'Max'}
							  );

	$self->{output}->perfdata_add(
								label => 'rcpa',
								unit => $metrics{'Unit'},
								value => $metrics{'RCPA'},
								warning => $self->{perfdata}->get_perfdata_for_output(label => 'warn_rcpa'),
								critical => $self->{perfdata}->get_perfdata_for_output(label => 'crit_rcpa'),
								min => 0,
								max => $metrics{'Max'}
							  );

	$self->{output}->perfdata_add(
								label => 'rpes',
								unit => $metrics{'Unit'},
								value => $metrics{'RPES'},
								warning => $self->{perfdata}->get_perfdata_for_output(label => 'warn_rpes'),
								critical => $self->{perfdata}->get_perfdata_for_output(label => 'crit_rpes'),
								min => 0,
								max => $metrics{'Max'}
							  );

    $self->{output}->perfdata_add(
								label => 'rpud',
								unit => $metrics{'Unit'},
								value => $metrics{'RPUD'},
								warning => $self->{perfdata}->get_perfdata_for_output(label => 'warn_rpud'),
								critical => $self->{perfdata}->get_perfdata_for_output(label => 'crit_rpud'),
								min => 0,
								max => $metrics{'Max'}
							  );

	$self->{output}->perfdata_add(
								label => 'rprd',
								unit => $metrics{'Unit'},
								value => $metrics{'RPRD'},
								warning => $self->{perfdata}->get_perfdata_for_output(label => 'warn_rprd'),
								critical => $self->{perfdata}->get_perfdata_for_output(label => 'crit_rprd'),
								min => 0,
								max => $metrics{'Max'}
							  );

	$self->{output}->perfdata_add(
								label => 'rpua',
								unit => $metrics{'Unit'},
								value => $metrics{'RPUA'},
								warning => $self->{perfdata}->get_perfdata_for_output(label => 'warn_rpua'),
								critical => $self->{perfdata}->get_perfdata_for_output(label => 'crit_rpua'),
								min => 0,
								max => $metrics{'Max'}
							  );
	$self->{output}->perfdata_add(
								label => 'rpra',
								unit => $metrics{'Unit'},
								value => $metrics{'RPRA'},
								warning => $self->{perfdata}->get_perfdata_for_output(label => 'warn_rpra'),
								critical => $self->{perfdata}->get_perfdata_for_output(label => 'crit_rpra'),
								min => 0,
								max => $metrics{'Max'}
							  );	
							  
    my $exit1 = $self->{perfdata}->threshold_check(value => $metrics{'RCPD'},
							threshold => [ 
								{ label => 'crit_rcpd', exit_litteral => 'critical' }, 
								{ label => 'warn_rcpd', exit_litteral => 'warning' }
							]);

    my $exit2 = $self->{perfdata}->threshold_check(value => $metrics{'RCPA'},
							threshold => [ 
								{ label => 'crit_rcpa', exit_litteral => 'critical' }, 
								{ label => 'warn_rcpa', exit_litteral => 'warning' }
							]);

    my $exit3 = $self->{perfdata}->threshold_check(value => $metrics{'RPES'},
							threshold => [ 
								{ label => 'crit_rpes', exit_litteral => 'critical' }, 
								{ label => 'warn_rpes', exit_litteral => 'warning' }
							]);
    my $exit4 = $self->{perfdata}->threshold_check(value => $metrics{'RPUD'},
							threshold => [ 
								{ label => 'crit_rpud', exit_litteral => 'critical' }, 
								{ label => 'warn_rpud', exit_litteral => 'warning' }
							]);

    my $exit5 = $self->{perfdata}->threshold_check(value => $metrics{'RPRD'},
							threshold => [ 
								{ label => 'crit_rprd', exit_litteral => 'critical' }, 
								{ label => 'warn_rprd', exit_litteral => 'warning' }
							]);

    my $exit6 = $self->{perfdata}->threshold_check(value => $metrics{'RPUA'},
							threshold => [ 
								{ label => 'crit_rpua', exit_litteral => 'critical' }, 
								{ label => 'warn_rpua', exit_litteral => 'warning' }
							]);
    my $exit7 = $self->{perfdata}->threshold_check(value => $metrics{'RPRA'},
							threshold => [ 
								{ label => 'crit_rpra', exit_litteral => 'critical' }, 
								{ label => 'warn_rpra', exit_litteral => 'warning' }
							]);							
    $exit = $self->{output}->get_most_critical(status => [ $exit1, $exit2, $exit3, $exit4, $exit5, $exit6, $exit7]);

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
