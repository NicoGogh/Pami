#!/bin/bash

# Vérification du nombre d'arguments
if [ $# -lt 2 ]; then
    echo "Usage: $0 <hostgroup_id> <period> [<option>]"
    echo "Period should be 'week' or 'month'"
    echo "Option can be 'w' for additional status '1'"
    exit 1
fi

# Récupération de l'ID du groupe d'hôtes depuis les arguments
hostgroup_id=$1

# Récupération de la période depuis les arguments
period=$2

# Vérification de la période
if [ "$period" != "week" ] && [ "$period" != "month" ]; then
    echo "Period should be 'week' or 'month'"
    exit 1
fi

# Vérification si l'option 'w' est passée en argument
if [ "$3" == "w" ]; then
    status_condition="and (status = '2' or status = '1')"
else
    status_condition="and status = '2'"
fi

# Calcul des dates en fonction de la période
if [ "$period" == "week" ]; then
    # Récupération de la semaine précédente
    # OK sous RHEL8
    # week_number=$(date +%V --date='-1 week')
    # start_date=$(date -d "last week monday")
    # end_date=$(date -d "last week monday +6 days")
    # Correction pour RHEL9
    week_number=$(date -d 'last week' +%V)
    start_date=$(date -d 'last week monday' +%Y-%m-%d)
    end_date=$(date -d 'last week sunday' +%Y-%m-%d)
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

# Utilisation du format %V qui commence la numérotation des semaines à partir du lundi
week_number=$(printf "%02d" $((10#$week_number)))

# Formatage des dates pour la requête SQL
start_date_formatted=$(date -d "$start_date" +'%Y-%m-%d')
end_date_formatted=$(date -d "$end_date" +'%Y-%m-%d')

# Nom du fichier CSV
if [ "$period" == "week" ]; then
    csv_file="EventLogs-s${week_number}-hg${hostgroup_id}.csv"
elif [ "$period" == "month" ]; then
    csv_file="EventLogs-${year}-${month}-hg${hostgroup_id}.csv"
fi

# Requête SQL
query="select 
    DATE_FORMAT(FROM_UNIXTIME(lg.ctime), '%Y-%m-%d %H:%i:%s') AS formatted_date,
    host_name,
    address,
    service_description,
    status,
    type,
    retry,
    lg.output
from centreon_storage.logs as lg 
JOIN
    centreon.hostgroup_relation AS hr ON lg.host_id = hr.host_host_id
join centreon_storage.hosts h on lg.host_id = h.host_id
where hr.hostgroup_hg_id = '$hostgroup_id'
    $status_condition
    and msg_type = '0'
    and type = '1'
    AND FROM_UNIXTIME(lg.ctime) >= '$start_date_formatted'
    AND FROM_UNIXTIME(lg.ctime) <= '$end_date_formatted';"

# Exécution de la requête SQL et écriture dans le fichier CSV
mysql -e "$query" -B -N | sed 's/\t/;/g' > "$csv_file"

echo "Query executed. Results saved in $csv_file"
