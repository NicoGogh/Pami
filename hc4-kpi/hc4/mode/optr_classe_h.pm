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
# /usr/lib64/nagios/plugins/centreon-plugins/centreon_plugins.pl --plugin=opt::hc4::plugin --mode=optr_classe_h --hostname=localhost
#	 --file=HC4-OPTR-CLASSE_H.sta --kpi=trafic_total --warning=0:50000 --critical=0:1000
#
######################################
package hc4::mode::optr_classe_h;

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

    $self->{warn_kpi} = $self->{option_results}->{warning};
    $self->{crit_kpi} = $self->{option_results}->{critical};

    if (($self->{perfdata}->threshold_validate(label => 'warn_kpi', value => $self->{warn_kpi})) == 0) {
       $self->{output}->add_option_msg(short_msg => "Wrong warning threshold '" . $self->{warn_kpi} . "'.");
       $self->{output}->option_exit();
    }

    if (($self->{perfdata}->threshold_validate(label => 'crit_kpi', value => $self->{crit_kpi})) == 0) {
       $self->{output}->add_option_msg(short_msg => "Wrong critical threshold '" . $self->{crit_kpi} . "'.");
       $self->{output}->option_exit();
    }
	
    if (!defined($self->{option_results}->{file})) {
       $self->{output}->add_option_msg(short_msg => "Need to specify a HC4 CLASSE file.");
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
    my $kpi		= $self->{option_results}->{kpi};
	#my @met;
	my %metrics;
	my $kpi_regex;
	
	if( $kpi eq "nb_total_app_presentes" ) {
		$kpi_regex			= "NOMBRE TOTAL D'APPELS PRESENTES";
		$metrics{'Regex'}	= '^\s+\*\s+NOMBRE\sTOTAL\sD\'APPELS\sPRESENTES\s+!\s+0+(\d+)\s+\*';
		$metrics{'Unit'}	= 'app';
		$metrics{'Max'}		= '';
		
	} elsif( $kpi eq "trafic_total" ) {
		$kpi_regex			= "TRAFIC TOTAL";
		$metrics{'Regex'}	= '^\s+\*\s+TRAFIC\sTOTAL\s+!\s+0*(\d+\.\d+)\s*\*';
		$metrics{'Unit'}	= 'erlang';
		$metrics{'Max'}		= '';
		
	} elsif( $kpi eq "eff_part_app_depart" ) {
		$kpi_regex			= "EFFIC. PARTIELLE APPELS DEPART";
		$metrics{'Regex'}	= '^\s+\*\s+EFFIC\.\sPARTIELLE\sAPPELS\sDEPART\s+!\s+0+(\d+)\s+\*';
		$metrics{'Unit'}	= '%';
		$metrics{'Max'}		= '100';
		
	} elsif( $kpi eq "eff_part_app_arrivee" ) {
		$kpi_regex			= "EFFIC. PARTIELLE APPELS ARRIVEE";
		$metrics{'Regex'}	= '^\s+\*\s+EFFIC\.\sPARTIELLE\sAPPELS\sARRIVEE\s+!\s+0+(\d+)\s+\*';
		$metrics{'Unit'}	= '%';
		$metrics{'Max'}		= '100';
		
	} elsif( $kpi eq "eff_part_app_interne" ) {
		$kpi_regex			= "EFFIC. PARTIELLE APPELS INTERNE";
		$metrics{'Regex'}	= '^\s+\*\s+EFFIC\.\sPARTIELLE\sAPPELS\sINTERNE\s+!\s+0+(\d+)\s+\*';
		$metrics{'Unit'}	= '%';
		$metrics{'Max'}		= '100';
		
	} elsif( $kpi eq "echec_depart_centre" ) {
		$kpi_regex			= "TAUX D'ECHEC DEPART DU CENTRE";
		$metrics{'Regex'}	= '^\s+\*\s+TAUX\sD\'ECHEC\sDEPART\sDU\sCENTRE\s+!\s+0+(\d+)\s+\*';
		$metrics{'Unit'}	= '%';
		$metrics{'Max'}		= '100';
		
	} elsif( $kpi eq "echec_arrivee_centre" ) {
		$kpi_regex			= "TAUX D'ECHEC ARRIVEE DU CENTRE";
		$metrics{'Regex'}	= '^\s+\*\s+TAUX\sD\'ECHEC\sARRIVEE\sDU\sCENTRE\s+!\s+0+(\d+)\s+\*';
		$metrics{'Unit'}	= '%';
		$metrics{'Max'}		= '100';
	}
	
	###### Traitement du fichier ##########

	open(FILE, "<", $filepath.$file) or die "Cannot open file:".$filepath.$file." - ".$!;
	  while (my $row = <FILE>) {
	  chomp $row;
	  #print $row."\n";
	  
	  if( $row =~ /$kpi_regex/ ) {
	    #print $row."\n";
		# regex match: mp-snap-8-1-MPPSMF;190;461;0;175;0.0;0;0;
		my ($value) = $row =~ qr/$metrics{'Regex'}/;
		#print "KPI: ".$value.".\n";
		
		#push(@met, $caps);
		#push(@met, $open);
		$metrics{'Kpi'}		= $kpi;
		$metrics{'Value'}	= $value;
		
	  }
    }
	
	#foreach (@met) {
	#  print $_."\n";
	
	#}

	#foreach (sort keys %metrics) {
	#  print $_."=".$metrics{$_}."\n";
	#}

    #my $value = 3;
    
    ###### Traitement standard #######

    if ( !defined($metrics{'Value'}) ) {
         #$self->{output}->output_add(severity => 'CRITICAL', short_msg => sprintf("KPI '%s' is %s", $kpi, 'not present'));
         $self->{output}->output_add(severity => 'WARNING', short_msg => sprintf("KPI '%s' is %s", $kpi, 'not present'));
         # $self->{output}->output_add(severity => 'OK', short_msg => sprintf("KPI '%s' is %s", $kpi, 'not present'));

    } else {

    my $msg = sprintf("%s: %s (%s)", $kpi_regex, $metrics{'Value'}, $metrics{'Unit'});
	
    $self->{output}->perfdata_add(
								label => 'value',
								unit => $metrics{'Unit'},
								value => $metrics{'Value'},
								warning => $self->{perfdata}->get_perfdata_for_output(label => 'warn_kpi'),
								critical => $self->{perfdata}->get_perfdata_for_output(label => 'crit_kpi'),
								min => 0,
								max => $metrics{'Max'}
							  );

    my $exit = $self->{perfdata}->threshold_check(value => $metrics{'Value'},
							threshold => [ 
								{ label => 'crit_kpi', exit_litteral => 'critical' }, 
								{ label => 'warn_kpi', exit_litteral => 'warning' }
							]);

    #my $exit = $self->{output}->get_most_critical(status => [ $exit1, $exit2 ]);
    $self->{output}->output_add(severity => $exit, short_msg => $msg);
}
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
