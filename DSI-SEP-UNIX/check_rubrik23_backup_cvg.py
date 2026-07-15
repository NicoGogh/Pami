#!/usr/bin/python3.9
# Ce script retourne un etat des sauvegardes unix
#
# Auteur : Antoine Faisandier
# Date : 23/10/2023
# Version rubrik polaris graphql 8.1.3-p3 
# Update 18/11/2025 by Marc GUEPY
# Change version python from 3.8 to 3.9

import requests
import json
import sys
from datetime import date
from datetime import datetime
from datetime import timezone
from datetime import timedelta

username = "client|Y3X2typHzS0RvlW1EaFNc309cdEFUm4b"
password = "RkTwLd56l7LgSPFcvkdPUsS7ipWK-qD5-SdTp2czPOLekNCgfXyJUjq2bwUBTAvB"

proxies = {
  "http": "http://srv-proxy.intranet.opt:3128",
  "https": "http://srv-proxy.intranet.opt:3128",
}

graphql_service_endpoint_api  = 'https://opt.my.rubrik.com/api'
graphql_service_endpoint_query = 'https://opt.my.rubrik.com/api/graphql'

header_auth_json = {'Content-Type': 'application/json'}
data_auth_json = {"client_id": username, "client_secret": password}

# Try to connect
try:
  resp_auth = requests.post(graphql_service_endpoint_api+'/client_token', json=data_auth_json, headers=header_auth_json, proxies=proxies)
  access_token = resp_auth.json()["access_token"]
except Exception as error:
  print("Impossible de se connecter:", error)
  sys.exit(2)

# Set http headers with token for auth session
header_token_json= {'Authorization': 'Bearer '+access_token,'Content-Type': 'application/json'}
# Get current date
today = date.today()
# Yesterday date
# Backup window : yesterday at 7 PM to today at 7 AM
yesterday = today - timedelta(days = 1)
datetime_snapshot_window = datetime(yesterday.year,yesterday.month,yesterday.day,19,00,00).replace(tzinfo=timezone(timedelta(hours=+11)))
#  ------------ Construct graphql query to return all failed backup ---------------
operation_name_all_backup = "ActivitySeriesConnection"

variables_all_backup = {
  "filters": {
    "lastActivityStatus": "FAILURE",
    "clusterType": "ON_PREM",
    "objectType": ["VMWARE_VM"],
    "lastActivityType": "BACKUP",
    "lastUpdatedTimeGt": yesterday.strftime('%Y-%m-%d')+"T19:00:00+11:00"
  }
}

query_all_backup = """
query ActivitySeriesConnection($filters: ActivitySeriesFilter) {
  activitySeriesConnection(filters: $filters) {
    count
    nodes{
      objectName,
      objectType,
      location
    }

  }
}
"""

payload_all_backup = {
    "operationName": operation_name_all_backup,
    "variables": variables_all_backup,
    "query": query_all_backup
}
# ------------------------------------------------------------------------------------

# ----- Construct graphql query in fonction to return if a vm have a success backup --
# return : bool 
def have_a_vm_sucess_backup(vm_name):
  operation_name_snapshot_vm = "VSphereVmNewConnection"

  variables_snapshot_vm = {  
    "filter": [
      {
        "field": "NAME",
        "texts": vm_name
      }
    ]
  }


  query_snapshot_vm = """
  query VSphereVmNewConnection($filter: [Filter!]) {
    vSphereVmNewConnection(filter: $filter) {
      nodes {
        name
        newestSnapshot {
          date
        }
      }
    }
  }
  """

  payload_snapshot_vm = {
      "operationName": operation_name_snapshot_vm,
      "variables": variables_snapshot_vm,
      "query": query_snapshot_vm
  }

  # request all backup for a vm
  try:
    resp_vm_success_backup = requests.post(graphql_service_endpoint_query, json=payload_snapshot_vm, headers=header_token_json, proxies=proxies)
    # resp example :
    #{'data': {'vSphereVmNewConnection': {'nodes': [{'name': 'sli-1012-int', 'newestSnapshot': {'date': '2023-10-23T09:08:54.000Z'}}, {'name': 'sli-1012-int', 'newestSnapshot': {'date': '2023-10-23T09:08:54.000Z'}}, {'name': 'sli-1012-int', 'newestSnapshot': None}]}}}
    vm_success_backup_json = resp_vm_success_backup.json()
    for newest_Snapshot_date in vm_success_backup_json["data"]["vSphereVmNewConnection"]["nodes"]:
      if newest_Snapshot_date["newestSnapshot"] is not None:
          date_snapshot = datetime.strptime(newest_Snapshot_date["newestSnapshot"]["date"],"%Y-%m-%dT%H:%M:%S.%fZ").replace(tzinfo=timezone.utc)
          if date_snapshot > datetime_snapshot_window:
            return True
  except Exception as error:
    # Destroy session
    requests.delete(graphql_service_endpoint_api+'/session', headers=header_token_json, proxies=proxies)
    print("Impossible de recuperer la liste des backups pour la vm : ", vm_name)
    sys.exit(2)
  return False
# ------------------------------------------------------------------------------------

# request all failed backup
try:
  resp_all_failed_backup = requests.post(graphql_service_endpoint_query, json=payload_all_backup, headers=header_token_json, proxies=proxies)
  # resp example:
  # {'count': 3, 'nodes': [{'objectName': 'sli-oradb-19c-rac-1-qul', 'objectType': 'VmwareVm'}, {'objectName': 'sli-oradb-19c-rac-3-qul', 'objectType': 'VmwareVm'}, {'objectName': 'sli-oradb-19c-rac-2-qul', 'objectType': 'VmwareVm'}]}}
  failed_backup_json = resp_all_failed_backup.json()
except Exception as error:
  # Destroy session
  requests.delete(graphql_service_endpoint_api+'/session', headers=header_token_json, proxies=proxies)
  print("Impossible de recuperer la liste des backups en failed:", error)
  sys.exit(2)

# Return OK for centreon if there is no failed backup
if failed_backup_json["data"]["activitySeriesConnection"]["count"] == 0:
  # Destroy session
  requests.delete(graphql_service_endpoint_api+'/session', headers=header_token_json, proxies=proxies)
  print("OK")
  sys.exit(0)

list_failed_vm = []
# For each failed backup ensure there are no success backup
for object_failed in failed_backup_json["data"]["activitySeriesConnection"]["nodes"]:
  object_name = object_failed["objectName"]
  # if object is a VM and is on a CVG vcenter
  if object_failed["objectType"] == "VmwareVm" and (object_failed["location"] == "cpi-vcsa-qul.intranet.opt" or object_failed["location"] == "cpi-vcsa-prd.intranet.opt" or object_failed["location"] == "sli-vcente-01-sby-pk5.intranet.opt" or object_failed["location"] == "sli-vcente-01-pre-cit.intranet.opt" or object_failed["location"] == "sli-vcente-01-prd-cit.intranet.opt"):
    # if the VM does not have a success backup after the failed backup 
    if not have_a_vm_sucess_backup(object_name):
      list_failed_vm.append(object_name)

if len(list_failed_vm) > 0:
  for failed_vm in list_failed_vm:
    print("VM : "+failed_vm)
  # Destroy session
  requests.delete(graphql_service_endpoint_api+'/session', headers=header_token_json, proxies=proxies)
  sys.exit(2)

# Destroy session
resp_del_auth = requests.delete(graphql_service_endpoint_api+'/session', headers=header_token_json, proxies=proxies)
print("OK")
sys.exit(0)

