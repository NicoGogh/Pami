#!/usr/bin/python3.9
# Ce script retourne un etat des sauvegardes unix
#
# Auteur : Antoine Faisandier
# Date : 23/10/2023
# Version rubrik polaris graphql 8.1.3-p3 
# https://rubrikinc.github.io/rubrik-api-documentation/api/auth/
# https://rubrikinc.github.io/rubrik-api-documentation/api/playground/
# Update 05/11/2025 by Marc GUEPY
# Change version python from 3.8 to 3.9

import requests
import json
import sys
from datetime import date
from datetime import datetime
from datetime import timezone
from datetime import timedelta

# vm windows list
list_vm_windows = [ "sli-smg-cc","sli-smg-sc-1","sli-smg-sc-2","client-win10-burwin","crystal-clx (Qual Colitax)","crystal-clx-prod","crystal-report (Prod TEL & BPWeb)","crystal-report-form","crystal-rpt-prd","IPS14-SQLCL-PRD","IPS14-SQLCL-QUL","pwd-win10-tst","sav-printers","sav-wds","SCC-QUALIF","sig-etafi","SOD-QUALIF","srv-ad03","srv-cetr01","srv-contact-prd","srv-contact-qul","srv-dev-crystal","srv-edge1","srv-edge1_2017-09-08_15-08-35","srv-efront-prod","srv-efront-qual","srv-fe1","srv-fic","srv-fic-cfp","srv-fic1","Srv-FwId-tst","srv-FwId2-tst","srv-kimprd","srv-mtsk","srv-myabcm","srv-paynet","srv-poly","srv-post","srv-post-form","srv-prd-adelia","srv-rh-prd","srv-rh-qul","srv-sig","srv-tmg","srv-tst-weboleti","srv-vb2003","srv-wac1","srv-wdm-mgmt","srv-webxp","srv-wifi1","srv-wsus-sav","sub-ca1","sup-dmz-win","SVI-QUALIF","temoin-deplVM","test-sp2013","tmg","TPL-Win2016-Dtc-dsktp-DSC-2","TPL-Win2016-Std-dsktp-DSC-Tmp","VM 2012 R2 avec Clef mac","win7-pc (x32 - Pro)","xp-test","spd-kemp360-prd","spd-vlm-prd1","spd-vlm-prd2","TPL-W2022-2108","TPL-Win2019-Std-Admin-DSC","TPL-2019STD","TPL-Win2019-Std-dsktp-DSC" ]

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
    "objectType": ["VMWARE_VM", "ORACLE_DB" ],
    "lastActivityType": ["BACKUP", "LOG_BACKUP", "ARCHIVE"],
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
      lastActivityType,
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
# ----- Construct graphql query in fonction to return if a vm have a success Archive --
# return : bool
def have_a_vm_sucess_archive(vm_name):
  operation_name_vm_archive = "ActivitySeriesConnection"

  variables_vm_archive = {
    "filters": {
      "objectName": vm_name,
      "lastActivityStatus": "SUCCESS",
      "clusterType": "ON_PREM",
      "objectType": ["VMWARE_VM" ],
      "lastActivityType": ["ARCHIVE"],
      "lastUpdatedTimeGt": yesterday.strftime('%Y-%m-%d')+"T19:00:00+11:00"
    }
  }  

  query_vm_archive = """
  query ActivitySeriesConnection($filters: ActivitySeriesFilter) {
    activitySeriesConnection(filters: $filters) {
      count
      nodes{
        objectName,
        lastUpdated
      }

    }
  }
  """

  payload_all_archive = {
      "operationName": operation_name_vm_archive,
      "variables": variables_vm_archive,
      "query": query_vm_archive
  }

  # request all backup for a vm
  try:
    resp_vm_success_archive = requests.post(graphql_service_endpoint_query, json=payload_all_archive, headers=header_token_json, proxies=proxies)
    vm_success_archive_json = resp_vm_success_archive.json()
    for newest_Snapshot_date in vm_success_archive_json["data"]["activitySeriesConnection"]["nodes"]:
      if newest_Snapshot_date["lastUpdated"] is not None:
          date_snapshot = datetime.strptime(newest_Snapshot_date["lastUpdated"],"%Y-%m-%dT%H:%M:%S.%fZ").replace(tzinfo=timezone.utc)
          if date_snapshot > datetime_snapshot_window:
            return True
  except Exception as error:
    # Destroy session
    requests.delete(graphql_service_endpoint_api+'/session', headers=header_token_json, proxies=proxies)
    print("Impossible de recuperer la liste des backups pour la vm : ", vm_name)
    sys.exit(2)
  return False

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
# ------------------------------------------------------------------------------------
# - Construct graphql query in fonction to return if an oracleDB have a success backup -
# return : bool 
def have_an_oracledb_sucess_backup(oracledb_name):
  operation_name_oracledb = "oracleDatabases"

  variables_oracledb = {
    "filter": [
      {
        "field": "NAME",
        "texts": oracledb_name
      }
    ]
  }


  query_oracledb = """
  query oracleDatabases($filter: [Filter!]) {
    oracleDatabases(filter: $filter) {
      nodes {
        name
        newestSnapshot {
          date
        }
      }
    }
  }
  """

  payload_oracledb = {
      "operationName": operation_name_oracledb,
      "variables": variables_oracledb,
      "query": query_oracledb
  }

# request all backup for an oracleDb
  try:
    resp_oracledb_success_backup = requests.post(graphql_service_endpoint_query, json=payload_oracledb, headers=header_token_json, proxies=proxies)
    # resp example :
    # {'data': {'oracleDatabases': {'nodes': [{'name': 'CRBUS', 'newestSnapshot': {'date': '2023-11-07T08:00:05.000Z'}}, {'name': 'CRBUS', 'newestSnapshot': {'date': '2023-11-07T08:00:05.000Z'}}]}}}
    oracledb_success_backup_json = resp_oracledb_success_backup.json()
    for newest_Snapshot_date in oracledb_success_backup_json["data"]["oracleDatabases"]["nodes"]:
      if newest_Snapshot_date["newestSnapshot"] is not None:
          date_snapshot = datetime.strptime(newest_Snapshot_date["newestSnapshot"]["date"],"%Y-%m-%dT%H:%M:%S.%fZ").replace(tzinfo=timezone.utc)
          if date_snapshot > datetime_snapshot_window:
            return True
  except Exception as error:
    # Destroy session
    requests.delete(graphql_service_endpoint_api+'/session', headers=header_token_json, proxies=proxies)
    print("Impossible de recuperer la liste des backups pour la db : ", oracledb_name)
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
list_failed_archive = []
list_failed_oracledb = []
# For each failed backup ensure there are no success backup become after the failed entry
for object_failed in failed_backup_json["data"]["activitySeriesConnection"]["nodes"]:
  object_name = object_failed["objectName"]
  # if object is a VM and is on our vcenter
  if object_failed["objectType"] == "VmwareVm" and (object_failed["location"] == "spi-vcsa-qul.intranet.opt" or object_failed["location"] == "spi-vcsa-prd.intranet.opt"):
    # if vm is not a windows host
    if not object_name.startswith("swi") and not object_name.startswith("swd") and not object_name.startswith("srv-cs") and not object_name.startswith("srv-ifs") and not object_name in list_vm_windows:
      # if is not an Archive
      if not object_failed["lastActivityType"] == "Archive":
        # if the VM backup does not have a success backup after the failed backup 
        if not have_a_vm_sucess_backup(object_name):
          list_failed_vm.append(object_name)
      else:
          if not have_a_vm_sucess_archive(object_name):
            list_failed_archive.append(object_name)
  
  # if object is an ORACLE_DB
  if object_failed["objectType"] == "OracleDb":
    #if the oracle db does not have a success backup after the failed backup
    if not have_an_oracledb_sucess_backup(object_name):
      list_failed_oracledb.append(object_name)

# Print uniq value
list_failed_vm = list(dict.fromkeys(list_failed_vm))
list_failed_oracledb = list(dict.fromkeys(list_failed_oracledb))
list_failed_archive = list(dict.fromkeys(list_failed_archive))

# Print all failed backup and quit with critical
if len(list_failed_vm) > 0 or len(list_failed_oracledb) > 0 or len(list_failed_archive) > 0:
  for failed_vm in list_failed_vm:
    print("VM : "+failed_vm)
  for failed_archive in list_failed_archive:
    print("Archive : "+failed_archive)
  for failed_oracledb in list_failed_oracledb:
    print("OracleDb : "+failed_oracledb)
  # Destroy session
  requests.delete(graphql_service_endpoint_api+'/session', headers=header_token_json, proxies=proxies)
  sys.exit(2)

# No failed backup : quit with success
# Destroy session
resp_del_auth = requests.delete(graphql_service_endpoint_api+'/session', headers=header_token_json, proxies=proxies)
print("OK")
sys.exit(0)
