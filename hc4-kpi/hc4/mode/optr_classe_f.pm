#!/usr/bin/perl

package hc4::mode::optr_classe_f;

use strict;
use warnings;

use base qw(centreon::plugins::mode);

sub new {
    my ($class, %options) = @_;
    my $self = $class->SUPER::new(package => __PACKAGE__, %options);
    bless $self, $class;
    
    $self->{version} = '1.0';
    $options{options}->add_options(arguments =>
                                {
                                  "file:s"                  => { name => 'file' },
                                  "kpi:s"                   => { name => 'kpi' },
                                  "metrics:s"               => { name => 'metrics' },
                                  "unit:s"                  => { name => 'unit' },
                                  "warning:s"               => { name => 'warning' },
                                  "critical:s"              => { name => 'critical' },
                                });

    return $self;
}

sub check_options {
    my ($self, %options) = @_;
    $self->SUPER::init(%options);

    if (($self->{perfdata}->threshold_validate(label => 'warning', value => $self->{option_results}->{warning})) == 0) {
       $self->{output}->add_option_msg(short_msg => "Wrong warning threshold '" . $self->{warning} . "'.");
       $self->{output}->option_exit();
    }
	
    if (($self->{perfdata}->threshold_validate(label => 'critical', value => $self->{option_results}->{critical})) == 0) {
       $self->{output}->add_option_msg(short_msg => "Wrong critical threshold '" . $self->{critical} . "'.");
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
}
sub run {
    my ($self, %options) = @_;
    my $dir	= "/var/lib/centreon/statistics/HC4/";
    my $file = $self->{option_results}->{file};
    # my $file	= "HC4-OPTR-CLASSE_F.sta";
    my $line;

    my $warning	= $self->{option_results}->{warning};
    my $critical = $self->{option_results}->{critical};

    my $kpiname = $self->{option_results}->{kpi};
    my $output = "Traffic \"$kpiname\" ";
    my $perf;
    my $unit	= $self->{option_results}->{unit};
    my $metricsname = $self->{option_results}->{metrics};
    my $min 	= 0;
    my $max 	= 0;
    my $perfdata;
    my $flag = 0;
    my $oneline2;
    my $status;
    
    # flag KPI found
    my $flag_f = 0;

    #############
    # Compteurs :
    #
    my @kpi;
    my %hash;

    open(FILEREF,$dir.$file) || die ("Erreur d'ouverture de FILEREF");

    while (<FILEREF>) {
        $line = $_;
        chomp($line);

        # look for the KPI
        if(!$flag) {
            if( $line =~ m/\b$kpiname\b/ ) {
                $flag = 1;
                $flag_f = 1;
                $oneline2 = $line;
            }
        # look for the values following the KPI
        } else {
            if( $line =~ m/^           [A-Z0-9]+/ ) {
                $oneline2 .= $line;
            } else {
                $flag = 0;
            }
        }
    }
    
    close(FILEREF);
    
    # critical error if KPI not found
    if (!$flag_f) {
        $output = "Traffic \"$kpiname\" inconnu";
        $status = "WARNING";
        $self->{output}->output_add(severity  => $status,
                                    short_msg => $output);
        $self->{output}->display();
        $self->{output}->exit();
    }
    
    # format the line like "VAL1=15.4:VAL2=0:VAL3=25 ..."
    $oneline2 =~ s/\s+$kpiname\s+//g;
    $oneline2 =~ s/\s*=\s+/=/g;
    $oneline2 =~ s/\s+/:/g;

    @kpi = split(':', $oneline2);

    # create a hash VAL1 => 12; VAL2 => 0; VAL3 => 3.26 ...
    foreach my $item (@kpi) {
      my ($i,$j)= split(/=/, $item);
      $hash{$i} = $j;
    }
    
    # contains all the status for each value
    my @arr_status;

    # loop for each hash key
    foreach my $key ( sort keys %hash ) {
        $perfdata = $hash{$key};
        $unit = "nb";
        
        if( $perfdata ne "" ) {
            push(@arr_status, $self->{perfdata}->threshold_check(value => $perfdata, threshold => [ { label => 'critical', 'exit_litteral' => 'critical' }, { label => 'warning', exit_litteral => 'warning' } ]));
        }

        if( $key eq "FOA" || $key eq "FOD" ) {
            $unit = "E";
        }
        $output .= "- $key:$perfdata ".$unit." ";
        # add perfdata for each value
        $self->{output}->perfdata_add(label    => $key,
                                      value    => $perfdata,
                                      unit     => $unit,
                                      warning  => $warning,
                                      critical => $critical,
                                      min      => $min,
                                      max      => $max);

    }
        
    # extract most critical status out of each value (critical > warning > ok)
    $status = $self->{output}->get_most_critical(status => [@arr_status]);
    
    $self->{output}->output_add(severity  => $status,
                                short_msg => $output);
    
    $self->{output}->display();
    $self->{output}->exit();
}

1;

__END__

=head1 CLASSE F

Display traffics of a single service

=over 8

=item B<--kpi>

ID of the service to monitor

=back

=cut
