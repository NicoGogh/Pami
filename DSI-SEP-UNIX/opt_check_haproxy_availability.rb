#!/usr/bin/env ruby
#
# Ce script controle l'etat des backend du serveur HAProxy dont l'url est passe en parametre 
#
# usage : opt_check_haproxy_availability.rb http://sli-lb-1-int
#
# Auteur : David MAJOREL
# Date : 11/04/2018
# Derniere modif : DMA 13/05/2020

require 'net/https'
require 'csv'

down_backends = []
backends_total = 0
down_servers = []
servers_total = 0
uri = URI.parse( File.join("#{ARGV[0]||'http://localhost'}","stats;csv") )

begin
  # prepare http/s connection
  http = Net::HTTP.new( uri.host, uri.port )
  request = Net::HTTP::Get.new( uri.request_uri )
  if uri.instance_of? URI::HTTPS
    http.use_ssl = true
    http.verify_mode = OpenSSL::SSL::VERIFY_NONE
  end

  # get response
  output = http.request( request )
  CSV.parse( output.body ) do |row|
    if row[1] == "BACKEND"
      backends_total = backends_total + 1
      down_backends << row[0] if row[17] == "DOWN"
    else
      servers_total = servers_total + 1
      down_servers << row[0] if row[17] == "DOWN"
    end
  end

  backends_down = down_backends.length
  servers_down = down_servers.length
  performance_data = " | backends_total=#{backends_total}, backends_down=#{backends_down}, servers_total=#{servers_total}, servers_down=#{servers_down}"

  case
    # aucun backend down
    when backends_down == 0 && servers_down == 0
      puts "OK - #{backends_total} backends UP / #{servers_total} servers UP" + performance_data
      exit 0

    # un ou plusieurs backend down
    when backends_down > 0
      if servers_down == 0
        puts "CRITICAL - #{backends_down}/#{backends_total} backends DOWN : #{down_backends.join(',')}" + performance_data
      else
        puts "CRITICAL - #{backends_down}/#{backends_total} backends DOWN - #{servers_down}/#{servers_total} servers DOWN : #{down_backends.join(',')}" + performance_data
      end
      exit 2

    # un ou plusieurs servers down
    when servers_down > 0
      puts "WARNING - #{servers_down}/#{servers_total} servers DOWN : #{down_servers.join(',')}" + performance_data
      exit 1

  end

rescue Errno::ECONNREFUSED => ex
  puts "CRITICAL - #{ex.message}"
  exit 1
rescue => ex
  puts "UNKNOWN - #{ex.message} #{ex.class}"
  exit 3
end

