#!/usr/bin/perl -w

package opec2m::mode::single;

use strict;
use warnings;
use base qw(centreon::plugins::mode);
use DateTime;

sub new {
    my ($class, %options) = @_;
    my $self = $class->SUPER::new(package => __PACKAGE__, %options);
    bless $self, $class;

    $self->{version} = '1.0';
    $options{options}->add_options(arguments =>
        {
        "hostname:s"    => { name => 'hostname' },
        "kpi:s"         => { name => 'kpi' },
        "metrics:s"     => { name => 'metrics', default => 'value' },
        "unit:s"        => { name => 'unit', default => 'nounit' },
        "warning:s"     => { name => 'warning' },
        "critical:s"    => { name => 'critical' },
        "time=s"        => { name => 'time', default => '15' },
        "debug"         => { name => 'debug' }
        });
        
    return $self;
}

sub check_options {
    my ($self, %options) = @_;
    $self->SUPER::init(%options);
    
    # doesn't work with special threshold such as "@0"
    # if ($self->{option_results}->{warning} > $self->{option_results}->{critical}) {
        # $self->{output}->add_option_msg(short_msg => "(--critical) must be superior to (--warning)");
        # $self->{output}->option_exit();
    # }
    if (($self->{perfdata}->threshold_validate(label => 'warning', value => $self->{option_results}->{warning})) == 0) {
        $self->{output}->add_option_msg(short_msg => "Wrong warning threshold '" . $self->{option_results}->{warning} . "'.");
        $self->{output}->option_exit();
    }
    if (($self->{perfdata}->threshold_validate(label => 'critical', value => $self->{option_results}->{critical})) == 0) {
        $self->{output}->add_option_msg(short_msg => "Wrong critical threshold '" . $self->{option_results}->{critical} . "'.");
        $self->{output}->option_exit();
    }
    # validate time
	if ($self->{option_results}->{time} !~ /^[0-9]+$/ || $self->{option_results}->{time} <= 0) {
		$self->{output}->add_option_msg(short_msg => "OPTION --time: Entrez une valeur entiere > 0");
		$self->{output}->option_exit();
	}
}

sub run {
    my ($self, %options) = @_;

    my $dir	= "/var/lib/centreon/statistics/HC4/";
    my $file	= "HC4-OPEC.sta";
    my $line;

    my $kpi = $self->{option_results}->{kpi};
    my $warning	= $self->{option_results}->{warning};
    my $critical	= $self->{option_results}->{critical};

    my $time = $self->{option_results}->{time};

    my $output;
    my $unit	= $self->{option_results}->{unit};
    my $metricsname = $self->{option_results}->{metrics};
    my $min 	= 0;
    my $max 	= 0;
    my $returnValue;
    my $status;

    my $date;

    # flag = 1 if value found, else 0
    my $flag_dep = 0;
    my $flag_arr = 0;

    # flag file too old
    my $flag_old = 0;

    my $ligne_dep = "";
    my $ligne_arr = "";

    # read file
    open(FILEREF,$dir.$file) || die ("Erreur d'ouverture de FILEREF");
    while (<FILEREF>) {
        $line = $_;
        chomp($line);

        if (!$flag_dep || !$flag_arr) {
            #Matches KPI ID
            if($line =~ m/-$kpi(\s*)?=/) {
                # OUT traffic
                if ($line =~ m/FAD.*=0+(.*?) \w+/) {
                    $ligne_dep = $line;
                    $flag_dep = 1;
                    next;
                # IN traffic
                } elsif ($line =~ m/FAA.*=0+(.*?) \w+/) {
                    $ligne_arr = $line;
                    $flag_arr = 1;
                    next;
                }
            }
        }
        # file date
        if ($line =~ m/^[0-9]{2}-[0-9]{2}-[0-9]{2} /) {
            $date = $line;
        }
    }
    close(FILEREF);

    my $kpiname = $kpi;

    my $returnValue_1;
    my $returnValue_2;

    # extract FAD traffic value
    my ($value_dep) = $ligne_dep =~ /=0+(.*?) \w+/;
    if (!$value_dep) {
        $value_dep = 0;
    }
    my $perfdata_1;

    # validate FAD traffic
    if (!$flag_dep) {
        $perfdata_1 = 0;
        $returnValue_1 = "VALEUR FAD MANQUANTE";
    } else {
        $perfdata_1 = $value_dep;
        $returnValue_1 = $value_dep;
    }

    # extract FAA traffic value
    my ($value_arr) = $ligne_arr =~ /=0+(.*?) \w+/;
    if (!$value_arr) {
        $value_arr = 0;
    }
    my $perfdata_2;

    # validate FAA traffic
    if (!$flag_arr) {
        $perfdata_2 = 0;
        $returnValue_2 = "VALEUR FAA MANQUANTE";
    } else {
        $perfdata_2 = $value_arr;
        $returnValue_2 = $value_arr;
    }

    # critical status and exit if KPI not found
    if (!$flag_dep && !$flag_arr) {
        $output = "Traffic \"$kpiname\" inconnu";
        $status = "CRITICAL";
        $self->{output}->output_add(severity  => $status,
                                    short_msg => $output);
        $self->{output}->display();
        $self->{output}->exit();
    } else {
        $output = "Traffic $kpiname - FD: $returnValue_1 ".$unit.", FA: $returnValue_2 ".$unit."";
    }

    # formatting file date using DateFile
    # extract date
    my ($date_d) = $date =~ /[0-9]{2}-[0-9]{2}-[0-9]{2}/g;
    my @date_arr = split /-/, $date_d;

    # extract hours:minutes
    my ($time_h) = $date =~ /[0-9]{2}:[0-9]{2}/g;
    my @time_arr = split /:/, $time_h;

    my $dt_file = DateTime->new(
      day       => $date_arr[0],
      month     => $date_arr[1],
      # concatenate "20" since we want the date to look like 01/01/2019 instead of 01/01/19, don't forget to update every century !
      year      => "20".$date_arr[2],
      hour      => $time_arr[0],
      minute    => $time_arr[1],
      time_zone => "local",
    );

    # current date
    my $dt_now = DateTime->now(time_zone => "local");

    # compare difference between both dates in minutes
    if ($dt_now->delta_ms($dt_file)->delta_minutes > $time) {
        $flag_old = 1;
    }

    my $metricsname_1 = $metricsname."_dep";
    my $metricsname_2 = $metricsname."_arr";

    my $stat = "";
    
    # special output if file too old
    if ($flag_old) {
        $stat = "FICHIER VIEUX DE PLUS DE ".$time." MINUTES (".$dt_now->delta_ms($dt_file)->delta_minutes.") - ";
    }
    
    # status for both values
    my $status1 = $self->{perfdata}->threshold_check(value => $perfdata_1, threshold => [ { label => 'critical', 'exit_litteral' => 'critical' }, { label => 'warning', exit_litteral => 'warning' } ]);
    my $status2 = $self->{perfdata}->threshold_check(value => $perfdata_2, threshold => [ { label => 'critical', 'exit_litteral' => 'critical' }, { label => 'warning', exit_litteral => 'warning' } ]);
    
    # evaluate the output status
    if ($status1 eq 'critical' || $status2 eq 'critical') {
        $status = 'critical';
    } elsif ($status1 eq 'warning' || $status2 eq 'warning' || $flag_old || !$flag_dep || !$flag_arr) {
        $status = 'warning';
    } else {
        $status = 'ok';
    }

    # special case if warning threshold set to 0
    # if ($warning == 0) {
        # if ($perfdata_1 == $warning && $perfdata_2 == $warning) {
            # $status = "CRITICAL";

            # $self->{output}->output_add(severity  => $status,
                                        # short_msg => $stat.$output);

            # $self->{output}->perfdata_add(label    => $metricsname_1,
                                          # value    => $perfdata_1,
                                          # unit     => $unit,
                                          # warning  => $warning,
                                          # critical => $critical,
                                          # min      => $min,
                                          # max      => $max);

            # $self->{output}->perfdata_add(label    => $metricsname_2,
                                          # value    => $perfdata_2,
                                          # unit     => $unit,
                                          # warning  => $warning,
                                          # critical => $critical,
                                          # min      => $min,
                                          # max      => $max);
            # $self->{output}->display();
            # $self->{output}->exit();
        # }
    # }

    # output
    $self->{output}->output_add(severity  => $status,
                                short_msg => $stat.$output);

    $self->{output}->perfdata_add(label    => $metricsname_1,
                                  value    => $perfdata_1,
                                  unit     => $unit,
                                  warning  => $warning,
                                  critical => $critical,
                                  min      => $min,
                                  max      => $max);

    $self->{output}->perfdata_add(label    => $metricsname_2,
                                  value    => $perfdata_2,
                                  unit     => $unit,
                                  warning  => $warning,
                                  critical => $critical,
                                  min      => $min,
                                  max      => $max);
    $self->{output}->display();
    $self->{output}->exit();
}

1;

__END__

=head1 MODE

Display traffics of a single service

=over 8

=item B<--kpi>

ID of the service to monitor

=item B<--time>

Display warning if file age > --time minutes

=back

=cut
