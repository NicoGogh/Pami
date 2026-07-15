#!/bin/bash

# Récupération de la date du mois précédent
last_month_start=$(date -d "last month" +'%Y-%m-01')
last_month_end=$(date -d "last month +1 month -1 day" +'%Y-%m-%d')
month=$(date -d "last month" +'%m')
year=$(date -d "last month" +'%Y')

# Fonction pour ajouter des zéros à gauche si nécessaire
function add_zeros {
    printf "%02d" $1
}

# 1) Sélection des hosts
query="SELECT host_id, host_name FROM centreon.host WHERE host_register ='1' AND host_activate = '1';"
mysql -e "$query" -B -N | sed 's/\t/;/g' > "$(add_zeros $month)_hosts.csv"

# 2) Sélection des services
query="SELECT h.host_name, s.service_id, s.service_description
FROM centreon.service AS s
JOIN centreon.host_service_relation AS hsr ON s.service_id = hsr.service_service_id
JOIN centreon.host AS h ON hsr.host_host_id = h.host_id
WHERE h.host_register ='1' AND h.host_activate = '1'
AND s.service_register = '1' AND s.service_activate = '1';"
mysql -e "$query" -B -N | sed 's/\t/;/g' > "$(add_zeros $month)_services.csv"

# 3) Sélection des contacts
query="SELECT contact_id, contact_name FROM centreon.contact WHERE contact_activate = '1' AND contact_register = '1';"
mysql -e "$query" -B -N | sed 's/\t/;/g' > "$(add_zeros $month)_contacts.csv"

# 4) Log actions sur les hosts
query="SELECT la.action_log_id, 
       DATE_FORMAT(FROM_UNIXTIME(la.action_log_date), '%Y-%m-%d %H:%i:%s') AS formatted_date, 
       la.object_type, 
       la.object_id, 
       la.object_name, 
       CASE la.action_type
           WHEN 'd' THEN 'delete'
           WHEN 'c' THEN 'modify'
           WHEN 'a' THEN 'add'
           ELSE la.action_type
       END AS formatted_action_type, 
       c.contact_name
FROM centreon_storage.log_action AS la
JOIN centreon.contact AS c ON la.log_contact_id = c.contact_id
WHERE la.object_type = 'host'
AND FROM_UNIXTIME(la.action_log_date) >= '$last_month_start'
AND FROM_UNIXTIME(la.action_log_date) <= '$last_month_end';"
mysql -e "$query" -B -N | sed 's/\t/;/g' > "$(add_zeros $month)_log_actions_hosts.csv"

# 5) Log actions sur les services
query="SELECT la.action_log_id, 
       DATE_FORMAT(FROM_UNIXTIME(la.action_log_date), '%Y-%m-%d %H:%i:%s') AS formatted_date, 
       la.object_type, 
       la.object_id, 
       la.object_name, 
       CASE la.action_type
           WHEN 'd' THEN 'delete'
           WHEN 'c' THEN 'modify'
           WHEN 'a' THEN 'add'
           ELSE la.action_type
       END AS formatted_action_type, 
       c.contact_name
FROM centreon_storage.log_action AS la
JOIN centreon.contact AS c ON la.log_contact_id = c.contact_id
WHERE la.object_type = 'service'
AND FROM_UNIXTIME(la.action_log_date) >= '$last_month_start'
AND FROM_UNIXTIME(la.action_log_date) <= '$last_month_end';"
mysql -e "$query" -B -N | sed 's/\t/;/g' > "$(add_zeros $month)_log_actions_services.csv"

# 6) Log actions sur les contacts
query="SELECT la.action_log_id, 
       DATE_FORMAT(FROM_UNIXTIME(la.action_log_date), '%Y-%m-%d %H:%i:%s') AS formatted_date, 
       la.object_type, 
       la.object_id, 
       la.object_name, 
       CASE la.action_type
           WHEN 'd' THEN 'delete'
           WHEN 'c' THEN 'modify'
           WHEN 'a' THEN 'add'
           ELSE la.action_type
       END AS formatted_action_type, 
       c.contact_name
FROM centreon_storage.log_action AS la
JOIN centreon.contact AS c ON la.log_contact_id = c.contact_id
WHERE la.object_type = 'contact'
AND FROM_UNIXTIME(la.action_log_date) >= '$last_month_start'
AND FROM_UNIXTIME(la.action_log_date) <= '$last_month_end';"
mysql -e "$query" -B -N | sed 's/\t/;/g' > "$(add_zeros $month)_log_actions_contacts.csv"

# 7) Liste des notifications par email
query="SELECT 
	log_id, 
	DATE_FORMAT(FROM_UNIXTIME(lg.ctime), '%Y-%m-%d %H:%i:%s') AS formatted_date,
    host_name,
    instance_name,
    notification_contact,
    service_description,
    output,
    status
FROM centreon_storage.logs as lg WHERE notification_cmd = 'OPT-service-notify-by-email'
AND FROM_UNIXTIME(lg.ctime) >= '$last_month_start'
AND FROM_UNIXTIME(lg.ctime) <= '$last_month_end';"
mysql -e "$query" -B -N | sed 's/\t/;/g' > "$(add_zeros $month)_notifications_emails.csv"

# 8) Liste des notifications par sms
query="SELECT 
	log_id, 
	DATE_FORMAT(FROM_UNIXTIME(lg.ctime), '%Y-%m-%d %H:%i:%s') AS formatted_date,
    host_name,
    instance_name,
    notification_contact,
    service_description,
    output,
    status
FROM centreon_storage.logs as lg WHERE notification_cmd = 'OPT-service-notify-by-sms'
AND FROM_UNIXTIME(lg.ctime) >= '$last_month_start'
AND FROM_UNIXTIME(lg.ctime) <= '$last_month_end';"
mysql -e "$query" -B -N | sed 's/\t/;/g' > "$(add_zeros $month)_notifications_sms.csv"


echo "CSV files generated."
