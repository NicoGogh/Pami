#!/usr/bin/perl -w

package opec2m::mode::cluster;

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
        "warning:s"     => { name => 'warning', default => '5' },
        "critical:s"    => { name => 'critical', default => '10' },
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
    # validate KPI list
    if ($self->{option_results}->{kpi} !~ "^[a-zA-Z0-9,]*\$") {
        $self->{output}->add_option_msg(short_msg => "Entrez une liste de KPIID separes par des virgules et sans espaces");
        $self->{output}->option_exit();
	}
}

sub run {
    my ($self, %options) = @_;

    my $dir	= "/var/lib/centreon/statistics/HC4/";
    my $file	= "HC4-OPEC.sta";
    my $line;

    my $kpiname = $self->{option_results}->{kpi};
	my @kpis = split /,/, $kpiname;
    # create a hash to store KPIs and associated values
	my %kpi_hash;
    # set "value found" flags to 0
	foreach my $kp (@kpis) {
		$kpi_hash{$kp}{flag_d} = 0;
        $kpi_hash{$kp}{flag_a} = 0;
	}

    my $warning	= $self->{option_results}->{warning};
    my $critical	= $self->{option_results}->{critical};

    my $time = $self->{option_results}->{time};

    my $output ="";
    my $prefix	= '';
    my $unit	= $self->{option_results}->{unit};
    my $metricsname = $self->{option_results}->{metrics};
    my $min 	= 0;
    my $max 	= 0;
    my $returnValue;
    my $status = "OK";

    my $date;

    # flag file too old
    my $flag_old = 0;

    my $ligne_dep = "";
    my $ligne_arr = "";

    open(FILEREF,$dir.$file) || die ("Erreur d'ouverture de FILEREF");
    my $i = 0;
    while (<FILEREF>) {
        $line = $_;
        chomp($line);

	    foreach my $kp (keys %kpi_hash) {
            if (!$kpi_hash{$kp}{flag_d} || !$kpi_hash{$kp}{flag_a}) {
                if($line =~ m/-$kp(\s*)?=/) {
                    # FAD traffic
                    if ($line =~ m/FAD.*=0+(.*?) \w+/) {
                        ($kpi_hash{$kp}{value_d}) = $line =~ /=0+(.*?) \w+/;
                        if (!$kpi_hash{$kp}{value_d}) {
                            $kpi_hash{$kp}{value_d} = 0;
                        }
                        $kpi_hash{$kp}{flag_d} = 1;
                        next;
                    # FAA traffic
                    } elsif ($line =~ m/FAA.*=0+(.*?) \w+/) {
                        ($kpi_hash{$kp}{value_a}) = $line =~ /=0+(.*?) \w+/;
                        if (!$kpi_hash{$kp}{value_a}) {
                            $kpi_hash{$kp}{value_a} = 0;
                        }
                        $kpi_hash{$kp}{flag_a} = 1;
                        next;
                    }
                }
            }
        }
      # file date
        if ($line =~ m/^[0-9]{2}-[0-9]{2}-[0-9]{2} /) {
            $date = $line;
        }
    }
    close(FILEREF);

    # total traffic FAD/FAA/FAD+FAA
    my $total_d = 0;
    my $total_a = 0;
    my $total_b = 0;

    # flag 1 traffic missing
    my $flag_m = 0;
    # flag both traffics missing for 1 service
    my $flag_b = 0;

    my $metricsname_1 = $metricsname."_dep";
    my $metricsname_2 = $metricsname."_arr";

    # add FAD and FAA traffics and check for missing values
    foreach my $kp (sort keys %kpi_hash) {
        if (!$kpi_hash{$kp}{flag_d} && !$kpi_hash{$kp}{flag_a}) {
            $output = $output."Traffic \"$kp\" inconnu - ";

            $kpi_hash{$kp}{value_d} = "Missing ";
            $kpi_hash{$kp}{value_a} = "Missing ";

            $kpi_hash{$kp}{perf_d} = 0;
            $kpi_hash{$kp}{perf_a} = 0;

            $flag_b = 1;

        } elsif (!$kpi_hash{$kp}{flag_d}) {
            $kpi_hash{$kp}{value_d} = "Missing ";
            $total_a += $kpi_hash{$kp}{value_a};

            $kpi_hash{$kp}{perf_d} = 0;
            $kpi_hash{$kp}{perf_a} = $kpi_hash{$kp}{value_a};

            $flag_m = 1;

        } elsif (!$kpi_hash{$kp}{flag_a}) {

            $total_d += $kpi_hash{$kp}{value_d};
            $kpi_hash{$kp}{value_a} = "Missing ";

            $kpi_hash{$kp}{perf_d} = $kpi_hash{$kp}{value_d};
            $kpi_hash{$kp}{perf_a} = 0;

            $flag_m = 1;

        } else {
            $total_d += $kpi_hash{$kp}{value_d};
            $total_a += $kpi_hash{$kp}{value_a};

            $kpi_hash{$kp}{perf_d} = $kpi_hash{$kp}{value_d};
            $kpi_hash{$kp}{perf_a} = $kpi_hash{$kp}{value_a};
        }
    }

    my $perfdata_1 = $total_d;
    my $returnValue_1 = $total_d;

    my $perfdata_2 = $total_a;
    my $returnValue_2 = $total_a;

    $total_b = $total_a + $total_d;

    $output = $output."Traffic $kpiname - FD: $returnValue_1 ".$unit.", FA: $returnValue_2 ".$unit."";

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

    my $stat = "";

    # special output if file too old
    if ($flag_old) {
        $stat = "FICHIER VIEUX DE PLUS DE ".$time." MINUTES (".$dt_now->delta_ms($dt_file)->delta_minutes.") - ";
    }

    if ($flag_m) {
        $stat = $stat."Value missing - ";
    }

    # total traffic status
    # my $status1 = $self->{perfdata}->threshold_check(value => $perfdata_1, threshold => [ { label => 'critical', 'exit_litteral' => 'critical' }, { label => 'warning', exit_litteral => 'warning' } ]);
    # my $status2 = $self->{perfdata}->threshold_check(value => $perfdata_2, threshold => [ { label => 'critical', 'exit_litteral' => 'critical' }, { label => 'warning', exit_litteral => 'warning' } ]);
    my $statust = $self->{perfdata}->threshold_check(value => $total_b, threshold => [ { label => 'critical', 'exit_litteral' => 'critical' }, { label => 'warning', exit_litteral => 'warning' } ]);

    # evaluate the output status
    if ($statust eq 'critical' || $flag_b) {
        $status = 'critical';
    } elsif ($statust eq 'warning' || $flag_old || $flag_m) {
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

Display addition of multiple services

=over 8

=item B<--kpi>

IDs of the services to monitor, separated by ",". Ex: ORAS1,ORAS2,ORAS3

=item B<--time>

Display warning if file age > --time (minutes)

=back

=cut
