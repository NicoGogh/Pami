#!/bin/bash

# Configuration des paramètres par défaut
GROUP_NAME=""
START_DATE="$(date --date='last month' +'%Y-%m-01')"
END_DATE="$(date --date='this month' +'%Y-%m-01')"
OUTPUT_DIR="/tmp"
DEBUG=0  # Mettre à 1 pour activer le mode debug

# Parsing des arguments
while [[ "$#" -gt 0 ]]; do
  case $1 in
    --group)
      GROUP_NAME="$2"
      shift 2
      ;;
    --start)
      START_DATE="$2"
      shift 2
      ;;
    --end)
      END_DATE="$2"
      shift 2
      ;;
    --output-dir)
      OUTPUT_DIR="$2"
      shift 2
      ;;
    --debug)
      DEBUG=1
      shift
      ;;
    *)
      echo "Usage: $0 --group <group_name> [--start YYYY-MM-DD] [--end YYYY-MM-DD] [--output-dir path] [--debug]"
      exit 1
      ;;
  esac
done

if [[ -z "$GROUP_NAME" ]]; then
  echo "Erreur: Vous devez spécifier un groupe d'hôtes avec --group."
  exit 1
fi

# Génération du fichier de sortie
MONTH=$(date -d "$START_DATE" +"%m")
YEAR=$(date -d "$START_DATE" +"%Y")
OUTPUT_FILE="$OUTPUT_DIR/availability_report_${GROUP_NAME}_${MONTH}_${YEAR}.csv"

echo "Host,Availability %,UP Time (s),DOWN Time (s),UNREACHABLE Time (s),Scheduled Downtime (s)" > "$OUTPUT_FILE"

# Requête SQL pour récupérer les hôtes et leurs index_id
SQL_QUERY="SELECT h.host_name, i.id AS rrd_id FROM centreon.host h
JOIN centreon.hostgroup_relation hr ON h.host_id = hr.host_host_id
JOIN centreon_storage.index_data i ON h.host_id = i.host_id
WHERE hr.hostgroup_hg_id = (SELECT hg_id FROM centreon.hostgroup WHERE hg_name = '$GROUP_NAME')
AND i.service_description = 'Ping'
AND h.host_activate = '1'
AND h.host_register = '1';"

echo "Récupération des données pour le groupe: $GROUP_NAME"
HOSTS_DATA=$(mysql -N -u noc_ro -p'noc_ro' -D centreon -e "$SQL_QUERY")

# Conversion des dates en timestamps Unix
START_TS=$(date -d "$START_DATE" +%s)
END_TS=$(date -d "$END_DATE" +%s)

# Traitement des RRD
while read -r HOST RRD_ID; do
  RRD_FILE="/var/lib/centreon/status/${RRD_ID}.rrd"
  if [[ -f "$RRD_FILE" ]]; then
    # Extraction des données avec rrdtool et nettoyage des valeurs
    DATA=$(rrdtool fetch "$RRD_FILE" AVERAGE --start "$START_TS" --end "$END_TS" | awk '
      NR>2 && $2 !~ /nan/ && $2 ~ /^[0-9.e+-]+$/ {print $1, $2}
    ')

    TOTAL_TIME=0
    UP_TIME=0
    DOWN_TIME=0
    UNREACHABLE_TIME=0

    while read -r TIMESTAMP VALUE; do
    if [[ ! -z "$VALUE" && "$VALUE" != "-nan" ]]; then
        CLEAN_VALUE=$(printf "%.0f" "$VALUE")
        if [[ "$CLEAN_VALUE" == "100" ]]; then
            UP_TIME=$((UP_TIME + 300))
        elif [[ "$CLEAN_VALUE" == "0" ]]; then
            DOWN_TIME=$((DOWN_TIME + 300))
        elif [[ "$CLEAN_VALUE" == "1" ]]; then
            UNREACHABLE_TIME=$((UNREACHABLE_TIME + 300))
        fi
    else
        # Si la valeur est -nan, considérer comme DOWN
        DOWN_TIME=$((DOWN_TIME + 300))
    fi
    TOTAL_TIME=$((TOTAL_TIME + 300))
    done <<< "$DATA"
    
    # Conversion en secondes (1 seconde par point, car step = 1)
    UP_TIME=$((UP_TIME * 1))
    DOWN_TIME=$((DOWN_TIME * 1))
    UNREACHABLE_TIME=$((UNREACHABLE_TIME * 1))

    # Calcul du pourcentage de disponibilité uniquement si TOTAL_TIME > 0
    if [[ "$TOTAL_TIME" -gt 0 ]]; then
      AVAILABILITY_PERCENT=$(echo "scale=2; ($UP_TIME / $TOTAL_TIME) * 100" | bc 2>/dev/null)
    else
      AVAILABILITY_PERCENT="0.00"
    fi

    # Vérification de la sortie `bc`
    if [[ ! "$AVAILABILITY_PERCENT" =~ ^[0-9]+(\.[0-9]+)?$ ]]; then
      AVAILABILITY_PERCENT="ERROR"
    fi

    # Récupération des downtime planifiés depuis la base de données
    DOWNTIME_QUERY="SELECT COALESCE(SUM(duration),0) FROM centreon_storage.downtimes WHERE host_id = (SELECT host_id FROM centreon.host WHERE host_name = '$HOST') AND start_time >= UNIX_TIMESTAMP('$START_DATE') AND end_time <= UNIX_TIMESTAMP('$END_DATE');"
    SCHEDULED_DOWNTIME=$(mysql -N -u noc_ro -p'noc_ro' -D centreon -e "$DOWNTIME_QUERY")

    # Debugging
    if [[ "$DEBUG" -eq 1 ]]; then
      echo "DEBUG: Host=$HOST, RRD_ID=$RRD_ID, UP_TIME=$UP_TIME, DOWN_TIME=$DOWN_TIME, TOTAL_TIME=$TOTAL_TIME, Availability=$AVAILABILITY_PERCENT%"
    fi

    echo "$HOST,$AVAILABILITY_PERCENT,$UP_TIME,$DOWN_TIME,$UNREACHABLE_TIME,$SCHEDULED_DOWNTIME" >> "$OUTPUT_FILE"
  else
    echo "Fichier RRD non trouvé pour $HOST ($RRD_ID), ignoré."
  fi
done <<< "$HOSTS_DATA"

echo "Rapport généré: $OUTPUT_FILE"
