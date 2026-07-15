#!/bin/bash

# Vérification du nombre d'arguments
if [ $# -ne 1 ]; then
    echo "Usage: $0 <hostgroup_id>"
    exit 1
fi

# Récupération de l'ID du groupe d'hôtes depuis les arguments
hostgroup_id=$1

# Récupération du mois précédent
month=$(date -d "last month" +'%m')
year=$(date -d "last month" +'%Y')

# Formatage du nom des fichiers CSV
csv_file_service="service_down_hg${hostgroup_id}_${month}.csv"
csv_file_downtime="downtime_hg${hostgroup_id}_${month}.csv"

# Formatage des dates pour les requêtes SQL
#start_date=$(date -d "$year-$month-01")
#end_date=$(date -d "$year-$month-01 +1 month -1 day")
#start_date_formatted=$(date -d "$start_date" +'%Y-%m-%d')
#end_date_formatted=$(date -d "$end_date" +'%Y-%m-%d')

#Formatage des dates pour les requêtes SQL
start_date="${year}-${month}-01"
start_date_formatted="${start_date}"
end_date_formatted=$(date -d "${start_date} +1 month -1 day" +'%Y-%m-%d')

# Requête SQL pour les services down
query_service="SELECT
    h.host_id,
    h.name,
    s.service_id,
    s.description,
    DATE_FORMAT(FROM_UNIXTIME(e.start_time), '%d-%m-%Y %H:%i') AS start,
    DATE_FORMAT(FROM_UNIXTIME(e.end_time), '%d-%m-%Y %H:%i') AS end,
    e.state
FROM
    centreon_storage.hosts AS h
JOIN
    centreon.host_template_relation AS tr ON h.host_id = tr.host_host_id
JOIN
    centreon_storage.services AS s ON h.host_id = s.host_id
JOIN
    centreon_storage.servicestateevents AS e ON e.service_id = s.service_id
JOIN
    centreon.host as hc on hc.host_id = h.host_id
JOIN
    centreon.hostgroup_relation AS hr ON hr.host_host_id = h.host_id
WHERE
    hc.host_activate = '1'
    AND hc.host_register = '1'
    AND hr.hostgroup_hg_id = '$hostgroup_id'
    AND e.state in (1,2)
    AND e.in_downtime = '0'
    AND e.start_time >= UNIX_TIMESTAMP('$start_date_formatted')
    AND e.start_time <= UNIX_TIMESTAMP('$end_date_formatted');"

# Requête SQL pour les downtimes
query_downtime="SELECT
    h.host_id,
    h.name,
    s.service_id,
    s.description,
    DATE_FORMAT(FROM_UNIXTIME(d.actual_start_time), '%d-%m-%Y %H:%i') AS start,
    DATE_FORMAT(FROM_UNIXTIME(d.actual_end_time), '%d-%m-%Y %H:%i') AS end
FROM
    centreon_storage.hosts AS h
JOIN
    centreon.host_template_relation AS tr ON h.host_id = tr.host_host_id
JOIN
    centreon_storage.services AS s ON h.host_id = s.host_id
JOIN
    centreon_storage.downtimes AS d ON d.service_id = s.service_id
JOIN
    centreon.host as hc on hc.host_id = h.host_id
JOIN
    centreon.hostgroup_relation AS hr ON hr.host_host_id = h.host_id
WHERE
    hc.host_activate = '1'
    AND hc.host_register = '1'
    AND hr.hostgroup_hg_id = '$hostgroup_id'
    AND d.actual_start_time >= UNIX_TIMESTAMP('$start_date_formatted')
    AND d.actual_start_time <= UNIX_TIMESTAMP('$end_date_formatted');"

# Exécution des requêtes SQL et écriture dans les fichiers CSV
mysql -e "$query_service" -B -N | sed 's/\t/;/g' > "$csv_file_service"
mysql -e "$query_downtime" -B -N | sed 's/\t/;/g' > "$csv_file_downtime"

#echo $query_service

echo "Queries executed. Results saved in $csv_file_service and $csv_file_downtime"

