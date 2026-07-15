#!/usr/bin/env ruby
#
# Ce script Nagios compare les serial de deux serveurs DNS sur une zone donnee
# et retourne une alerte critique ou warning selon l'ecart constate
#
# usage : ./check_optnc_dns.rb slave_ip master_ip zone_to_check critical_threshold warning_threshold
#
# TODO: mieux gerer les timeouts reseau/dns
#
# Auteur : David MAJOREL
# Date : 29/10/2014
# Derniere modif : DMA 08/08/2016

require 'resolv'
require 'socket'

# parameters
slave = ARGV[0] || "10.244.7.129"
master = ARGV[1] || "10.244.12.3"
zone = ARGV[2] || "intranet.opt"
critical_lag_threshold = ARGV[3].to_i || 4
warning_lag_threshold = ARGV[4].to_i || 2

slave_serial = 0
master_serial = 0

begin

# get serial from slave
Resolv::DNS.open( :nameserver => slave ) do |dns|
  soa = dns.getresources( zone, Resolv::DNS::Resource::IN::SOA )
  slave_serial = soa.first.serial
end

# get serial from master
Resolv::DNS.open( :nameserver => master ) do |dns|
  soa = dns.getresources( zone, Resolv::DNS::Resource::IN::SOA )
  master_serial = soa.first.serial
end

metrics = "|lag=#{master_serial-slave_serial};;;;"

case
  # un serial n'a pas pu etre recupere
  when (master_serial == 0 || slave_serial == 0)
    puts "CRITICAL - cannot get serial for zone '#{zone}'"
    exit 2

  # les serials sont identiques
  when master_serial == slave_serial
    puts "OK - zone '#{zone}' is up to date (#{slave_serial})#{metrics}"
    exit 0

  # il y a une difference, mais que l'on peut ignorer
  when (master_serial - slave_serial) <= warning_lag_threshold
    puts "OK - zone '#{zone}' lags a bit behind (m: #{master_serial}, s: #{slave_serial}), ignore it#{metrics}"
    exit 0

  # il y a une grosse difference de serial
  when (master_serial - slave_serial) >= critical_lag_threshold
    puts "CRITICAL - zone '#{zone}' lags behind (m: #{master_serial}, s: #{slave_serial})#{metrics}"
    exit 2

  # le serial du slave est en retard (pas encore synchro)
  when master_serial > slave_serial
    puts "WARNING - zone '#{zone}' lags behind (m: #{master_serial}, s: #{slave_serial})#{metrics}"
    exit 1

  else
    # le serial du slave est en avance (ca peut arriver, si on compare deux slaves)
    puts "WARNING - zone '#{zone}' is ahead (m: #{master_serial}, s: #{slave_serial})#{metrics}"
    exit 1
end

rescue => ex
  puts "UNKNOWN - #{ex.message}"
  exit 3
end
