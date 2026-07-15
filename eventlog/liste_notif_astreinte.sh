#!/bin/bash

####### 05-11-2025 MGU #######
# Correction date pour RHEL9 # 
##############################

# Vérification du nombre d'arguments
if [ $# -lt 2 ]; then
    echo "Usage: $0 <period> <notification_type>"
    echo "Period should be 'week' or 'month'"
    echo "Notification type should be 'mail' or 'sms'"
    exit 1
fi

# Récupération des arguments
period=$1
notification_type=$2

# Vérification de la période
if [ "$period" != "week" ] && [ "$period" != "month" ]; then
    echo "Period should be 'week' or 'month'"
    exit 1
fi

# Vérification du type de notification
if [ "$notification_type" != "mail" ] && [ "$notification_type" != "sms" ]; then
    echo "Notification type should be 'mail' or 'sms'"
    exit 1
fi

# Calcul des dates en fonction de la période
if [ "$period" == "week" ]; then
    # Récupération de la semaine précédente
    # OK sous RHEL8
    # week_number=$(date +%V --date='-1 week')
    # start_date=$(date -d "last week wednesday")
    # end_date=$(date -d "last week wednesday +6 days")
    # Correction pour RHEL9
    week_number=$(date -d 'last week' +%V)
    start_date=$(date -d 'last week wednesday' +%Y-%m-%d)
    end_date=$(date -d 'last week wednesday +6 days' +%Y-%m-%d)
elif [ "$period" == "month" ]; then
    # Récupération du mois précédent
    # OK sous RHEL8
    # month=$(date -d "last month" +'%m')
    # year=$(date -d "last month" +'%Y')
    # start_date=$(date -d "$year-$month-01")
    # end_date=$(date -d "$year-$month-01 +1 month -1 day")
    # Correction pour RHEL9
    month=$(date -d 'last month' +%m)
    year=$(date -d 'last month' +%Y)
    start_date=$(date -d "$year-$month-01" +%Y-%m-%d)
    end_date=$(date -d "$year-$month-01 +1 month -1 day" +%Y-%m-%d)
fi

# Formatage des dates pour la requête SQL 
# start_date_formatted=$(date -d "$start_date" +'%Y-%m-%d')
# end_date_formatted=$(date -d "$end_date" +'%Y-%m-%d')

# Configuration de la requête SQL et du fichier CSV en fonction du type de notification
if [ "$notification_type" == "mail" ]; then
    csv_file="notifsLogs-${period}-$(date +%V --date='-1 week')-mail.csv"
    query="SELECT 
        log_id, 
        DATE_FORMAT(FROM_UNIXTIME(lg.ctime), '%Y-%m-%d %H:%i:%s') AS formatted_date,
        host_name,
        instance_name,
        notification_contact,
        service_description,
        output,
        status
    FROM 
        centreon_storage.logs AS lg 
    WHERE 
        notification_cmd = 'OPT-service-notify-by-email'
        AND lg.ctime >= UNIX_TIMESTAMP('$start_date')
        AND lg.ctime < UNIX_TIMESTAMP('$end_date')
        AND notification_contact IN ('DT-CERT-COEUR-Astreinte-Mail-H24', 'DT-CERT-ACCES-Astreinte-Mail', 'DT-CERT-Astreinte-Coeur-Mail');"
elif [ "$notification_type" == "sms" ]; then
    csv_file="notifsLogs-${period}-$(date +%V --date='-1 week')-sms.csv"
    query="SELECT 
        log_id, 
        DATE_FORMAT(FROM_UNIXTIME(lg.ctime), '%Y-%m-%d %H:%i:%s') AS formatted_date,
        host_name,
        instance_name,
        notification_contact,
        service_description,
        output,
        status
    FROM 
        centreon_storage.logs AS lg 
    WHERE 
        notification_cmd = 'OPT-service-notify-by-sms'
        AND lg.ctime >= UNIX_TIMESTAMP('$start_date')
        AND lg.ctime < UNIX_TIMESTAMP('$end_date')
        AND notification_contact IN ('DT-CERT-COEUR-Astreinte-SMS-773503', 'DT-CERT-COEUR-Astreinte-SMS-HSE-773503', 'DT-CERT-ACCES-Astreinte-SMS-703636', 'DT-CERT-ACCES-Astreinte-SMS-HSE-703636');"
fi

# Exécution de la requête SQL et écriture dans le fichier CSV
mysql -e "$query" -B -N | sed 's/\t/;/g' > "$csv_file"

echo "Query executed. Results saved in $csv_file"
