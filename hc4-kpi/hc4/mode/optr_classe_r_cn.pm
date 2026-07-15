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
#  URA=  1  RCPD=        46 RCPA=        30 RPES=       184			  RPUD=       277 RPRD=         0 RPUA=       107 RPRA=         0 
#    CN  0  RCSD=        10 RCSA=         2 RSES=        60 		  RSUD=        26 RSRD=         0 RSUA=        11 RSRA=         0 
#    CN  1  RCSD=         8 RCSA=         8 RSES=        60           RSUD=        40 RSRD=         0 RSUA=        18 RSRA=         0 
#		...
#
######################################
package hc4::mode::optr_classe_r_cn;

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

    ($self->{warn_rcsd}, $self->{warn_rcsa}, $self->{warn_rses}, $self->{warn_rsua}, $self->{warn_rsud}, $self->{warn_rsra}, $self->{warn_rsrd}) = split /,/, $self->{option_results}->{warning};
    ($self->{crit_rcsd}, $self->{crit_rcsa}, $self->{crit_rses}, $self->{crit_rsua}, $self->{crit_rsud}, $self->{crit_rsra}, $self->{crit_rsrd}) = split /,/, $self->{option_results}->{warning};

    if (($self->{perfdata}->threshold_validate(label => 'warn_rcsd', value => $self->{warn_rcsd})) == 0) {
       $self->{output}->add_option_msg(short_msg => "Wrong warning threshold '" . $self->{warn_rcsd} . "'.");
       $self->{output}->option_exit();
    }
    if (($self->{perfdata}->threshold_validate(label => 'warn_rcsa', value => $self->{warn_rcsa})) == 0) {
       $self->{output}->add_option_msg(short_msg => "Wrong warning threshold '" . $self->{warn_rcsa} . "'.");
       $self->{output}->option_exit();
    }
    if (($self->{perfdata}->threshold_validate(label => 'warn_rses', value => $self->{warn_rses})) == 0) {
       $self->{output}->add_option_msg(short_msg => "Wrong warning threshold '" . $self->{warn_rses} . "'.");
       $self->{output}->option_exit();
    }
	if (($self->{perfdata}->threshold_validate(label => 'warn_rsua', value => $self->{warn_rsua})) == 0) {
       $self->{output}->add_option_msg(short_msg => "Wrong warning threshold '" . $self->{warn_rsua} . "'.");
       $self->{output}->option_exit();
    }
    if (($self->{perfdata}->threshold_validate(label => 'warn_rsud', value => $self->{warn_rsud})) == 0) {
       $self->{output}->add_option_msg(short_msg => "Wrong warning threshold '" . $self->{warn_rsud} . "'.");
       $self->{output}->option_exit();
    }
    if (($self->{perfdata}->threshold_validate(label => 'warn_rsra', value => $self->{warn_rsra})) == 0) {
       $self->{output}->add_option_msg(short_msg => "Wrong warning threshold '" . $self->{warn_rsra} . "'.");
       $self->{output}->option_exit();
    }
    if (($self->{perfdata}->threshold_validate(label => 'warn_rsrd', value => $self->{warn_rsrd})) == 0) {
       $self->{output}->add_option_msg(short_msg => "Wrong warning threshold '" . $self->{warn_rsrd} . "'.");
       $self->{output}->option_exit();
    }
	
    if (($self->{perfdata}->threshold_validate(label => 'crit_rcsd', value => $self->{crit_rcsd})) == 0) {
       $self->{output}->add_option_msg(short_msg => "Wrong warning threshold '" . $self->{crit_rcsd} . "'.");
       $self->{output}->option_exit();
    }
    if (($self->{perfdata}->threshold_validate(label => 'crit_rcsa', value => $self->{crit_rcsa})) == 0) {
       $self->{output}->add_option_msg(short_msg => "Wrong critical threshold '" . $self->{crit_rcsa} . "'.");
       $self->{output}->option_exit();
    }
    if (($self->{perfdata}->threshold_validate(label => 'crit_rses', value => $self->{crit_rses})) == 0) {
       $self->{output}->add_option_msg(short_msg => "Wrong critical threshold '" . $self->{crit_rses} . "'.");
       $self->{output}->option_exit();
    }
	if (($self->{perfdata}->threshold_validate(label => 'crit_rsua', value => $self->{crit_rsua})) == 0) {
       $self->{output}->add_option_msg(short_msg => "Wrong critical threshold '" . $self->{crit_rsua} . "'.");
       $self->{output}->option_exit();
    }
    if (($self->{perfdata}->threshold_validate(label => 'crit_rsud', value => $self->{crit_rsud})) == 0) {
       $self->{output}->add_option_msg(short_msg => "Wrong critical threshold '" . $self->{crit_rsud} . "'.");
       $self->{output}->option_exit();
    }
    if (($self->{perfdata}->threshold_validate(label => 'crit_rsra', value => $self->{crit_rsra})) == 0) {
       $self->{output}->add_option_msg(short_msg => "Wrong critical threshold '" . $self->{crit_rsra} . "'.");
       $self->{output}->option_exit();
    }
    if (($self->{perfdata}->threshold_validate(label => 'crit_rsrd', value => $self->{crit_rsrd})) == 0) {
       $self->{output}->add_option_msg(short_msg => "Wrong critical threshold '" . $self->{crit_rsrd} . "'.");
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
    my ($kpi, $kpi_cn) = split /,/, $self->{option_results}->{kpi};	#--kpi='URA=2 ou --kpi='URA=2,CN=2'
    #my ($extra_kpi, $kpi_cn) = split /!/, $extra_kpi_b;
    #print "KPI: ".$kpi." - XKPI: ".$extra_kpi." - CN: ".$kpi_cn."\n".
	my %metrics;
	my $kpi_regex;
	my $kpi_regex_cn;
	my $msg;
	my $exit;
	my $flag_ura = 'NULL';
	
	$kpi_regex = $kpi;
	if( length($kpi_regex) == 5 ) {
		substr($kpi_regex, 4, 0) = '  ';
	
	} elsif( length($kpi_regex) == 6 ) {
		substr($kpi_regex, 4, 0) = ' ';
	
	}

	$kpi_cn =~ s/=/ /;
	$kpi_regex_cn = $kpi_cn;
	if( length($kpi_regex_cn) == 4 ) {
		substr($kpi_regex_cn, 3, 0) = ' ';

	}
	
	#   URA=  1  RCPD=        48 RCPA=        23 RPES=       184           RPUD=       238 RPRD=         0 RPUA=        82           RPRA=         0
	$metrics{'Regex'}		= '^\s+URA=\s+\d+\s+RCPD=\s+(\d+)\sRCPA=\s+(\d+)\sRPES=\s+(\d+)\s+RPUD=\s+(\d+)\sRPRD=\s+(\d+)\sRPUA=\s+(\d+)\s+RPRA=\s+(\d+)';
	$metrics{'Regex_CN'}	= '^\s+CN\s+\d+\s+RCSD=\s+(\d+)\sRCSA=\s+(\d+)\sRSES=\s+(\d+)\s+RSUD=\s+(\d+)\sRSRD=\s+(\d+)\sRSUA=\s+(\d+)\s+RSRA=\s+(\d+)';
	$metrics{'Unit'}		= 'app';
	$metrics{'Max'}			= '';

	###### Traitement du fichier ##########

	$flag_ura = 0;
	
	open(FILE, "<", $filepath.$file) or die "Cannot open file:".$filepath.$file." - ".$!;
	  while (my $row = <FILE>) {
	  chomp $row;
	  #print $flag_ura.": ".$row."\n";

	  if( $row =~ qr/$kpi_regex\s+RCPD/ ) {
	    $flag_ura = "OK";
	  
	  } elsif( $row =~ /URA/ ) {
		$flag_ura = "NOK";
	  }

		
		if ( $flag_ura eq "OK" && $kpi_cn =~ /CN/ && $row =~ qr/$kpi_regex_cn\s+RCSD/ ) {
		#print $row."\n";
		  my ($rcsd, $rcsa, $rses, $rsud, $rsrd, $rsua, $rsra) = $row =~ qr/$metrics{'Regex_CN'}/;
		  #print "KPI: ".$rcsd.".\n";
		  
		  $metrics{'Kpi'}		= $kpi_cn;
		  $metrics{'RCSD'}		= $rcsd;
		  $metrics{'RCSA'}		= $rcsa;
		  $metrics{'RSES'}		= $rses;
		  $metrics{'RSUD'}		= $rsud;
		  $metrics{'RSRD'}		= $rsrd;
		  $metrics{'RSUA'}		= $rsua;
		  $metrics{'RSRA'}		= $rsra;
		
		  $flag_ura = "NOK";
		}
		
    }
	
	#foreach (sort keys %metrics) {
	#  print $_."=".$metrics{$_}."\n";
	#}

    ###### Traitement standard #######

    if ( !defined($metrics{'RCSD'}) && !defined($metrics{'RCSA'}) ) {
         #$self->{output}->output_add(severity => 'CRITICAL', short_msg => sprintf("KPI '%s' is %s", $kpi, 'not present'));
         $self->{output}->output_add(severity => 'OK', short_msg => sprintf("KPI '%s':'%s' is %s",  $kpi, $kpi_cn, 'not present'));

    } else {
	
	$msg = sprintf("%s:%s - %s:%s (%s), %s:%s (%s), %s:%s (%s), %s:%s (%s), %s:%s (%s), %s:%s (%s), %s:%s (%s)", 
					$kpi, $kpi_cn,
					'RCSD', $metrics{'RCSD'}, $metrics{'Unit'},
					'RCSA', $metrics{'RCSA'}, $metrics{'Unit'},
					'RSES', $metrics{'RSES'}, $metrics{'Unit'},
					'RSUD', $metrics{'RSUD'}, $metrics{'Unit'},
					'RSRD', $metrics{'RSRD'}, $metrics{'Unit'},
					'RSUA', $metrics{'RSUA'}, $metrics{'Unit'},
					'RSRA', $metrics{'RSRA'}, $metrics{'Unit'}
					);
		
    $self->{output}->perfdata_add(
								label => 'rcsd',
								unit => $metrics{'Unit'},
								value => $metrics{'RCSD'},
								warning => $self->{perfdata}->get_perfdata_for_output(label => 'warn_rcsd'),
								critical => $self->{perfdata}->get_perfdata_for_output(label => 'crit_rcsd'),
								min => 0,
								max => $metrics{'Max'}
							  );

	$self->{output}->perfdata_add(
								label => 'rcsa',
								unit => $metrics{'Unit'},
								value => $metrics{'RCSA'},
								warning => $self->{perfdata}->get_perfdata_for_output(label => 'warn_rcsa'),
								critical => $self->{perfdata}->get_perfdata_for_output(label => 'crit_rcsa'),
								min => 0,
								max => $metrics{'Max'}
							  );

	$self->{output}->perfdata_add(
								label => 'rses',
								unit => $metrics{'Unit'},
								value => $metrics{'RSES'},
								warning => $self->{perfdata}->get_perfdata_for_output(label => 'warn_rses'),
								critical => $self->{perfdata}->get_perfdata_for_output(label => 'crit_rses'),
								min => 0,
								max => $metrics{'Max'}
							  );
	$self->{output}->perfdata_add(
								label => 'rsud',
								unit => $metrics{'Unit'},
								value => $metrics{'RSUD'},
								warning => $self->{perfdata}->get_perfdata_for_output(label => 'warn_rsud'),
								critical => $self->{perfdata}->get_perfdata_for_output(label => 'crit_rsud'),
								min => 0,
								max => $metrics{'Max'}
							  );

    $self->{output}->perfdata_add(
								label => 'rsrd',
								unit => $metrics{'Unit'},
								value => $metrics{'RSRD'},
								warning => $self->{perfdata}->get_perfdata_for_output(label => 'warn_rsrd'),
								critical => $self->{perfdata}->get_perfdata_for_output(label => 'crit_rsrd'),
								min => 0,
								max => $metrics{'Max'}
							  );

	$self->{output}->perfdata_add(
								label => 'rsua',
								unit => $metrics{'Unit'},
								value => $metrics{'RSUA'},
								warning => $self->{perfdata}->get_perfdata_for_output(label => 'warn_rsua'),
								critical => $self->{perfdata}->get_perfdata_for_output(label => 'crit_rsua'),
								min => 0,
								max => $metrics{'Max'}
							  );

	$self->{output}->perfdata_add(
								label => 'rsra',
								unit => $metrics{'Unit'},
								value => $metrics{'RSRA'},
								warning => $self->{perfdata}->get_perfdata_for_output(label => 'warn_rsra'),
								critical => $self->{perfdata}->get_perfdata_for_output(label => 'crit_rsra'),
								min => 0,
								max => $metrics{'Max'}
							  );							  
    my $exit1 = $self->{perfdata}->threshold_check(value => $metrics{'RCSD'},
							threshold => [ 
								{ label => 'crit_rcsd', exit_litteral => 'critical' }, 
								{ label => 'warn_rcsd', exit_litteral => 'warning' }
							]);

    my $exit2 = $self->{perfdata}->threshold_check(value => $metrics{'RCSA'},
							threshold => [ 
								{ label => 'crit_rcsa', exit_litteral => 'critical' }, 
								{ label => 'warn_rcsa', exit_litteral => 'warning' }
							]);

    my $exit3 = $self->{perfdata}->threshold_check(value => $metrics{'RSES'},
							threshold => [ 
								{ label => 'crit_rses', exit_litteral => 'critical' }, 
								{ label => 'warn_rses', exit_litteral => 'warning' }
							]);
    my $exit4 = $self->{perfdata}->threshold_check(value => $metrics{'RSUD'},
							threshold => [ 
								{ label => 'crit_rpd', exit_litteral => 'critical' }, 
								{ label => 'warn_rpd', exit_litteral => 'warning' }
							]);

    my $exit5 = $self->{perfdata}->threshold_check(value => $metrics{'RSRD'},
							threshold => [ 
								{ label => 'crit_rrd', exit_litteral => 'critical' }, 
								{ label => 'warn_rrd', exit_litteral => 'warning' }
							]);

    my $exit6 = $self->{perfdata}->threshold_check(value => $metrics{'RSUA'},
							threshold => [ 
								{ label => 'crit_rsua', exit_litteral => 'critical' },
								{ label => 'warn_rsua', exit_litteral => 'warning' }
							]);

    my $exit7 = $self->{perfdata}->threshold_check(value => $metrics{'RSRA'},
							threshold => [ 
								{ label => 'crit_rsra', exit_litteral => 'critical' }, 
								{ label => 'warn_rsra', exit_litteral => 'warning' }
							]);

    $exit = $self->{output}->get_most_critical(status => [ $exit1, $exit2, $exit3, $exit4, $exit5, $exit6, $exit7 ]);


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
