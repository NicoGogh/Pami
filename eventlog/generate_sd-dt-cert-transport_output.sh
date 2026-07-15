#!/bin/bash

# Récupération du mois précédent
month=$(date -d "last month" +'%m')
year=$(date -d "last month" +'%Y')

# Formatage du nom de fichier
csv_file_service="service_down_hg45_output_${month}.csv"

# Formatage des dates pour les requêtes SQL
start_date="${year}-${month}-01"
start_date_formatted="${start_date}"
end_date_formatted=$(date -d "${start_date} +1 month -1 day" +'%Y-%m-%d')


# Requête SQL pour les services de type trap

query_service="SELECT DISTINCT
    logs.host_id,
    logs.host_name,
    logs.service_id,
    logs.service_description,
    FROM_UNIXTIME(servicestateevents.start_time) AS start_time_readable,
    FROM_UNIXTIME(servicestateevents.end_time) AS end_time_readable,
    CONCAT(
        FLOOR((servicestateevents.end_time - servicestateevents.start_time) / 86400), ' days : ',
        SEC_TO_TIME((servicestateevents.end_time - servicestateevents.start_time) % 86400)
    ) AS duration,
    logs.output,
    logs.status
FROM (
    SELECT
    h.host_id,
    h.host_name,
    l.service_id,
    l.service_description,
    l.ctime,
    l.output,
    l.status
FROM centreon_storage.logs AS l
JOIN centreon.hostgroup_relation AS hr 
    ON l.host_id = hr.host_host_id
JOIN centreon.host AS h
    ON h.host_id = l.host_id
WHERE hr.hostgroup_hg_id = 45
) AS logs
JOIN centreon_storage.servicestateevents
    ON logs.host_id = servicestateevents.host_id
    AND logs.service_id = servicestateevents.service_id
    AND logs.ctime = servicestateevents.start_time
	AND servicestateevents.start_time >= UNIX_TIMESTAMP('${start_date_formatted} 00:00:00')
    AND servicestateevents.start_time <= UNIX_TIMESTAMP('${end_date_formatted} 23:59:59')
    AND logs.status in (2,1);"

# Exécution des requêtes SQL et écriture dans les fichiers CSV
mysql -e "$query_service" -B -N | sed 's/\t/;/g' > "$csv_file_service"

#echo $query_service

echo "Queries executed. Results saved in $csv_file_service"
