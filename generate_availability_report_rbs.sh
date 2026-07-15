#!/bin/bash

START_DATE="$(date --date='last month' +'%Y-%m-01')"
END_DATE="$(date --date='this month' +'%Y-%m-01')"
OUTPUT_DIR="/tmp"
EMAIL=""
DEBUG=0

while [[ "$#" -gt 0 ]]; do
  case $1 in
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
    --email)
      EMAIL="$2"
      shift 2
      ;;
    --debug)
      DEBUG=1
      shift
      ;;
    *)
      echo "Usage: $0 [--start YYYY-MM-DD] [--end YYYY-MM-DD] [--output-dir path] [--email user@domain] [--debug]"
      exit 1
      ;;
  esac
done

MONTH=$(date -d "$START_DATE" +"%m")
YEAR=$(date -d "$START_DATE" +"%Y")
BASENAME="availability_RBS_${MONTH}_${YEAR}"
OUTPUT_FILE="$OUTPUT_DIR/${BASENAME}.csv"
ENRICHED_FILE="$OUTPUT_DIR/${BASENAME}_with_clients.csv"

echo "Host,Availability %,UP Time (s),DOWN Time (s),UNREACHABLE Time (s),Scheduled Downtime (s)" > "$OUTPUT_FILE"

SQL_QUERY="SELECT h.host_name, i.id AS rrd_id FROM centreon.host h
JOIN centreon_storage.index_data i ON h.host_id = i.host_id
WHERE h.host_name LIKE 'RAD-RBS-%'
AND i.service_description = 'Service Global'
AND h.host_activate = '1'
AND h.host_register = '1';"

echo "Récupération des hôtes RAD-RBS-* avec le service 'Service Global'..."
HOSTS_DATA=$(mysql -N -u noc_ro -p'noc_ro' -D centreon -e "$SQL_QUERY")

START_TS=$(date -d "$START_DATE" +%s)
END_TS=$(date -d "$END_DATE" +%s)

while read -r HOST RRD_ID; do
  RRD_FILE="/var/lib/centreon/status/${RRD_ID}.rrd"
  if [[ -f "$RRD_FILE" ]]; then
    DATA=$(rrdtool fetch "$RRD_FILE" AVERAGE --start "$START_TS" --end "$END_TS" | awk 'NR>2 && $2 !~ /nan/ && $2 ~ /^[0-9.e+-]+$/ {print $1, $2}')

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
        DOWN_TIME=$((DOWN_TIME + 300))
      fi
      TOTAL_TIME=$((TOTAL_TIME + 300))
    done <<< "$DATA"

    AVAILABILITY_PERCENT="0.00"
    if [[ "$TOTAL_TIME" -gt 0 ]]; then
      AVAILABILITY_PERCENT=$(echo "scale=2; ($UP_TIME / $TOTAL_TIME) * 100" | bc 2>/dev/null)
    fi

    if [[ ! "$AVAILABILITY_PERCENT" =~ ^[0-9]+(\.[0-9]+)?$ ]]; then
      AVAILABILITY_PERCENT="ERROR"
    fi

    DOWNTIME_QUERY="SELECT COALESCE(SUM(duration),0) FROM centreon_storage.downtimes 
    WHERE host_id = (SELECT host_id FROM centreon.host WHERE host_name = '$HOST') 
    AND service_id = (
      SELECT s.service_id 
      FROM centreon.service s 
      JOIN centreon.host_service_relation hsr ON s.service_id = hsr.service_service_id 
      JOIN centreon.host h ON h.host_id = hsr.host_host_id 
      WHERE s.service_description = 'Service Global' AND h.host_name = '$HOST'
    )
    AND start_time >= UNIX_TIMESTAMP('$START_DATE') 
    AND end_time <= UNIX_TIMESTAMP('$END_DATE');"

    SCHEDULED_DOWNTIME=$(mysql -N -u noc_ro -p'noc_ro' -D centreon -e "$DOWNTIME_QUERY")

    if [[ "$DEBUG" -eq 1 ]]; then
      echo "DEBUG: Host=$HOST, RRD_ID=$RRD_ID, UP_TIME=$UP_TIME, DOWN_TIME=$DOWN_TIME, AVAIL=$AVAILABILITY_PERCENT%"
    fi

    echo "$HOST,$AVAILABILITY_PERCENT,$UP_TIME,$DOWN_TIME,$UNREACHABLE_TIME,$SCHEDULED_DOWNTIME" >> "$OUTPUT_FILE"
  else
    echo "Fichier RRD non trouvé pour $HOST ($RRD_ID), ignoré."
  fi
done <<< "$HOSTS_DATA"

echo "🔄 Enrichissement avec données clients..."

# Création du fichier enrichi
echo "Host,Availability %,UP Time (s),DOWN Time (s),UNREACHABLE Time (s),Scheduled Downtime (s),Trigramme,Nb clients" > "$ENRICHED_FILE"

# Récupérer données clients
CLIENTS_DATA=$(mysql -N -u noc_ro -p'noc_ro' -D ref_site -e "SELECT trig, \`Moyenne de nb_user\` FROM RBS_Nb_clients;")

# Lire les données dans un tableau associatif
declare -A CLIENT_MAP
while IFS=$'\t' read -r TRIG NB; do
  CLIENT_MAP["$TRIG"]="$NB"
done <<< "$CLIENTS_DATA"

tail -n +2 "$OUTPUT_FILE" | while IFS=',' read -r HOST AVAIL UP DOWN UNRCH SDT; do
  TRIG=$(echo "$HOST" | sed -E 's/^RAD-RBS-//')
  NB_CLIENTS="${CLIENT_MAP[$TRIG]}"
  echo "$HOST,$AVAIL,$UP,$DOWN,$UNRCH,$SDT,$TRIG,$NB_CLIENTS" >> "$ENRICHED_FILE"
done

echo "✅ Fichier enrichi : $ENRICHED_FILE"

# Envoi par mail si adresse spécifiée
if [[ -n "$EMAIL" ]]; then
  echo "📨 Envoi du fichier à $EMAIL..."
  echo "Veuillez trouver ci-joint le rapport de disponibilité des RBS ($MONTH/$YEAR)." | mail -s "Rapport disponibilité RBS $MONTH/$YEAR" -a "$ENRICHED_FILE" -c "DT-CSNO-Admin@opt.nc" "$EMAIL"
  rm -f "$ENRICHED_FILE"
  echo "🧹 Fichier supprimé après envoi."
fi
