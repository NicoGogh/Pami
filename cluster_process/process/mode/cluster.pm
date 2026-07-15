#!/usr/bin/perl

package process::mode::cluster;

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
                                  "host:s"                  => { name => 'host' },
                                  "remote:s"                => { name => 'remote' },
                                  "process:s"               => { name => 'process' },
                                  "port:s"                  => { name => 'port' },
                                  "warning_total:s"         => { name => 'warning_total' },
                                  "critical_total:s"        => { name => 'critical_total' },
                                  "warning_local:s"         => { name => 'warning_local' },
                                  "critical_local:s"        => { name => 'critical_local' },
                                  "community:s"             => { name => 'community', default => 'public'},
                                  "snmp_v:s"          => { name => 'snmp_v' , default => '2c' },
                                });

    return $self;
}

sub check_options {
    my ($self, %options) = @_;
    $self->SUPER::init(%options);

    if (($self->{perfdata}->threshold_validate(label => 'warning_total', value => $self->{option_results}->{warning_total})) == 0) {
       $self->{output}->add_option_msg(short_msg => "Wrong warning threshold '" . $self->{option_results}->{warning_total} . "'.");
       $self->{output}->option_exit();
    }

    if (($self->{perfdata}->threshold_validate(label => 'critical_total', value => $self->{option_results}->{critical_total})) == 0) {
       $self->{output}->add_option_msg(short_msg => "Wrong critical threshold '" . $self->{option_results}->{critical_total} . "'.");
       $self->{output}->option_exit();
    }

    if (($self->{perfdata}->threshold_validate(label => 'warning_local', value => $self->{option_results}->{warning_local})) == 0) {
       $self->{output}->add_option_msg(short_msg => "Wrong warning threshold '" . $self->{option_results}->{warning_local} . "'.");
       $self->{output}->option_exit();
    }

    if (($self->{perfdata}->threshold_validate(label => 'critical_local', value => $self->{option_results}->{critical_local})) == 0) {
       $self->{output}->add_option_msg(short_msg => "Wrong critical threshold '" . $self->{option_results}->{critical_local} . "'.");
       $self->{output}->option_exit();
    }

    if (!defined($self->{option_results}->{host})) {
       $self->{output}->add_option_msg(short_msg => "Need to specify a local host.");
       $self->{output}->option_exit();
    }

    if (!defined($self->{option_results}->{process})) {
       $self->{output}->add_option_msg(short_msg => "Need to specify a process.");
       $self->{output}->option_exit();
    }

}
sub run {
    my ($self, %options) = @_;

    my $warning_total   = $self->{option_results}->{warning_total};
    my $critical_total = $self->{option_results}->{critical_total};
    my $warning_local   = $self->{option_results}->{warning_local};
    my $critical_local = $self->{option_results}->{critical_local};

    my $host = $self->{option_results}->{host};
    my @remote_hosts = split /,/, $self->{option_results}->{remote};
    my $version = $self->{option_results}->{snmp_v};
    my $community = $self->{option_results}->{community};
    my $process = $self->{option_results}->{process};
    my $port = $self->{option_results}->{port};

    my $perf;
    my $perfdata;

    my %hash;

    # local
#    my $res_local = `/usr/lib/nagios/plugins/centreon_plugins.pl --plugin=os::linux::snmp::plugin --mode=processcount --hostname=$host --snmp-version='$version' --snmp-community='$community' --snmp-port=$port --process-status --process-name=$process --process-path='' --process-args='' --regexp-name --regexp-path --regexp-args --warning=$warning_local --critical=$critical_local`;

    my $res_local = `/usr/lib/centreon/plugins/centreon_linux_snmp.pl plugin=os::linux::snmp::plugin --mode=processcount --hostname=$host --snmp-version='$version' --snmp-community='$community' --snmp-port=$port --process-status --process-name=$process --process-path='' --process-args='' --regexp-name --regexp-path --regexp-args --warning=$warning_local --critical=$critical_local`;

    # extract number of processes
    my ($local_proc) = $res_local =~ /running: (\d+)/;

    # start to count with the number of local processes
    my $total_processes = $local_proc;

    my $proc;

    # get number of processes for each remote host
    foreach my $item (@remote_hosts) {
#        $hash{$item} = `/usr/lib/nagios/plugins/centreon_plugins.pl --plugin=os::linux::snmp::plugin --mode=processcount --hostname=$item --snmp-version='$version' --snmp-community='$community' --snmp-port=$port --process-status --process-name=$process --process-path='' --process-args='' --regexp-name --regexp-path --regexp-args --warning='' --critical=''`;

        $hash{$item} = `/usr/lib/centreon/plugins/centreon_linux_snmp.pl --plugin=os::linux::snmp::plugin --mode=processcount --hostname=$item --snmp-version='$version' --snmp-community='$community' --snmp-port=$port --process-status --process-name=$process --process-path='' --process-args='' --regexp-name --regexp-path --regexp-args --warning='' --critical=''`;


        ($proc) = $hash{$item} =~ /running: (\d+)/;
        $total_processes += $proc;
    }

    # status for local and total
    my $status_local = $self->{perfdata}->threshold_check(value => $local_proc, threshold => [ { label => 'critical_local', 'exit_litteral' => 'critical' }, { label => 'warning_local', exit_litteral => 'warning' } ]);
    my $status_total = $self->{perfdata}->threshold_check(value => $total_processes, threshold => [ { label => 'critical_total', 'exit_litteral' => 'critical' }, { label => 'warning_total', exit_litteral => 'warning' } ]);

    # extract most critical status
    my $status = $self->{output}->get_most_critical(status => [$status_local, $status_total]);

    # perfdata
    $self->{output}->perfdata_add(label    => "nbproc-total",
                                  value    => $total_processes,
                                  unit     => "process(es)",
                                  warning  => $warning_total,
                                  critical => $critical_total,
                                  min      => 0,
                                  max      => 0);

    $self->{output}->perfdata_add(label    => "nbproc-local",
                                  value    => $local_proc,
                                  unit     => "process(es)",
                                  warning  => $warning_local,
                                  critical => $critical_local,
                                  min      => 0,
                                  max      => 0);

    $self->{output}->output_add(severity  => $status,
                                short_msg => "Total number of processes running: $total_processes (local: $local_proc)");
    $self->{output}->display();
    $self->{output}->exit();
}

1;

__END__

=head1 CLASSE F

Display number of processes running on multiple hosts (local + remotes)

=over 8

=back

=cut

