#!/usr/bin/env python
# Ce script Retourne un etat des noeuds du cluster rubrik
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
import traceback
import base64

# Disable SSL self-signed certificates
urllib3.disable_warnings()

authent="YWRtaW46cnVicmlrNG9wdA=="
url_api="/api/internal/node"

# Parse the -n argument
""" If the script has no options then exit the script
Option usage:
-n <node_IP or node_hostname>
"""

if len(sys.argv) != 3:
  print "***" +  sys.argv[0] + " usage: -n <node IP or hostname>"
  os._exit(1)

myopts, args = getopt.getopt(sys.argv[1:],"n:")
for opt, opt_value in myopts:
  if opt == '-n':
    node = opt_value

header = {'Accept':'application/json', 'Authorization':'Basic '+authent}

# Form REST API call, execute call, grab JSON and then sort it
try:
  url = 'https://' + node + url_api
  response = requests.get(url, headers=header, verify=False, timeout=15)
  data = response.json()
except:
  print 'UNKNOWN: Rubrik is unreachable'
  sys.exit(1)

items = []
for item in data['data']:
  items.append(item)
  filtered_data = sorted(items, key=lambda x:x['status'].lower())

# Print the results to STDOUT
for i in filtered_data:
  print i['id']+': ' +i['status']
  if i['status'] == 'BAD':
    sys.exit(2)

sys.exit(0)
