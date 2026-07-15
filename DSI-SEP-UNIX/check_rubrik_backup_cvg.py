#!/usr/bin/env python
# Ce script Retourne un etat des backups du cluster rubrik
#
# Auteur : Antoine Faisandier
# Date : 05/01/2018
# Version rubrik 4.0.5

import json
import requests
import base64
import sys
import os
import getopt
import requests
import urllib3
import urllib2
import traceback
import base64
import csv
import ssl

# Disable SSL self-signed certificates
urllib3.disable_warnings()

url_report_cit = "/api/internal/report/CustomReport%3A%3A%3A9f807ad1-65ed-442e-94bc-82bc9212868c/csv_link"
url_report_csb = "/api/internal/report/CustomReport%3A%3A%3A9b731a01-dab6-41a3-adbc-175cee2c736c/csv_link"
# Parse the -n argument
""" If the script has no options then exit the script
Option usage:
-n <node_IP or node_hostname> -c <cluster: cit|csb>
"""

if len(sys.argv) != 5:
  print "***" +  sys.argv[0] + " usage: -n <node IP or hostname> -c <cluster: cit|csb>"
  os._exit(1)

myopts, args = getopt.getopt(sys.argv[1:],"n:c:")
for opt, opt_value in myopts:
  if opt == '-n':
    node = opt_value
  elif opt == '-c':
    cluster = opt_value.lower()

# Setup HTTP header
header = {'Accept':'application/json', 'Authorization':'Basic YWRtaW46cnVicmlrNG9wdA=='}

# Form REST API call
if cluster == "cit":
  url = 'https://' + node + url_report_cit
if cluster == "csb":
  url = 'https://' + node + url_report_csb

try:
  response = requests.get(url, headers=header, verify=False, timeout=15)
  data_url_csv_download = response.json()
  getcsv = urllib2.urlopen(data_url_csv_download, context=ssl._create_unverified_context())
  cr = list(csv.reader(getcsv))
except:
  print 'UNKNOWN: Rubrik is unreachable'
  sys.exit(1)

items = []
exist = False

# Rechercher les backup failed
for row in cr:
  if row[0] == 'Failed':
    # eviter les doublons
    for item in items:
      if item[2] == row[2] and item[3] == row[3] and item[4] == row[4]:
        exist = True
    if not exist:
      if row[5] == "CVG Standard":
        items.append(row)
    exist = False

# Si il y a un backup succeed alors on enleve de la liste
for item in items:
  deleted = False
  for row_search_succeeded in cr:
    if item[2] == row_search_succeeded[2] and item[3] == row_search_succeeded[3] and item[4] == row_search_succeeded[4] and row_search_succeeded[0] == 'Succeeded':
      # si element de la liste n a pas deja ete supprime
      if not deleted:
        items.remove(item)
        deleted = True

if len(items) > 0:
  print "CRITICAL: " + str(len(items)) + " failed backup"
  for item in items:
      print "VM:" + item[2]
  sys.exit(2)
else:
  print 'OK: Rubrik backup succeeded'
  sys.exit(0)
