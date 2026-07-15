#!/usr/bin/env python
# Ce script Retourne un etat des backups du cluster rubrik
#
# Auteur : Antoine Faisandier
# Date : 21/09/2018
# Version rubrik 4.1.2-p2-2450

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
from datetime import datetime

# Disable SSL self-signed certificates
urllib3.disable_warnings()

# liste des vm windows
list_vm_windows = [ "sli-smg-cc","sli-smg-sc-1","sli-smg-sc-2","client-win10-burwin","crystal-clx (Qual Colitax)","crystal-clx-prod","crystal-report (Prod TEL & BPWeb)","crystal-report-form","crystal-rpt-prd","IPS14-SQLCL-PRD","IPS14-SQLCL-QUL","pwd-win10-tst","sav-printers","sav-wds","SCC-QUALIF","sig-etafi","SOD-QUALIF","srv-ad03","srv-cetr01","srv-contact-prd","srv-contact-qul","srv-dev-crystal","srv-edge1","srv-edge1_2017-09-08_15-08-35","srv-efront-prod","srv-efront-qual","srv-fe1","srv-fic","srv-fic-cfp","srv-fic1","Srv-FwId-tst","srv-FwId2-tst","srv-kimprd","srv-mtsk","srv-myabcm","srv-paynet","srv-poly","srv-post","srv-post-form","srv-prd-adelia","srv-rh-prd","srv-rh-qul","srv-sig","srv-tmg","srv-tst-weboleti","srv-vb2003","srv-wac1","srv-wdm-mgmt","srv-webxp","srv-wifi1","srv-wsus-sav","sub-ca1","sup-dmz-win","SVI-QUALIF","temoin-deplVM","test-sp2013","tmg","TPL-Win2016-Dtc-dsktp-DSC-2","TPL-Win2016-Std-dsktp-DSC-Tmp","VM 2012 R2 avec Clef mac","win7-pc (x32 - Pro)","xp-test","spd-kemp360-prd","spd-vlm-prd1","spd-vlm-prd2" ]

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
#  print row
  if row[0] == 'Failed':
    # eviter les doublons
    for item in items:
      if item[2] == row[2] and item[3] == row[3] and item[4] == row[4]:
        exist = True
    if not exist:
      items.append(row)
    exist = False


real_failed_backup = list(items)
# Si il y a un backup succeed alors on enleve de la liste
for item in items:
  deleted = False
  for row_search_succeeded in cr:
    if item[2] == row_search_succeeded[2] and item[3] == row_search_succeeded[3] and item[4] == row_search_succeeded[4] and row_search_succeeded[0] == 'Succeeded':
      # si element de la liste n a pas deja ete supprime
      if not deleted:
        real_failed_backup.remove(item)
        deleted = True


rubrik_failed_objects = []
# garder uniquement les objets windows opt
for item in real_failed_backup:
  if item[5] != "CVG Standard":
    if item[3] == "SQL Server DB":    
      launch_date = datetime.strptime(item[6],"%Y-%m-%d %H:%M:%S")
      if launch_date.hour >= 19 or launch_date.hour <= 7:
        rubrik_failed_objects.append(item) 

    if item[2].startswith("swi") or item[2].startswith("swd") or item[2].startswith("srv-cs") or item[2].startswith("srv-ifs") or item[2] in list_vm_windows or item[5] == "Bronze NAS" or item[3] == "Windows Fileset":
      rubrik_failed_objects.append(item)

if len(rubrik_failed_objects) > 0:
  print "CRITICAL: " + str(len(rubrik_failed_objects)) + " failed backup"
  for item in rubrik_failed_objects:
    item_found = 0
    if item[5] == "Bronze NAS":
      item_found = 1
      print "Fileset: " + item[4]
    if item[3] == "SQL Server DB":
      item_found = 1
      print "MSSQL: " + item[2]
    if item[3] == "vSphere VM":
      item_found = 1
      print "VM: " + item[2]
    if item[3] == "Windows Fileset":
      item_found = 1
      print "Windows Hosts: " + item[4]
    if item_found == 0:
      print "Object: " + item[1] +" "+ item[2] +" "+ item[3] +" "+ item[4]
  sys.exit(2)
else:
  print 'OK: Rubrik backup succeeded'
  sys.exit(0)
