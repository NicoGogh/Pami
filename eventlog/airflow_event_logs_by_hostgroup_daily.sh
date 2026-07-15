#!/bin/bash
 
# Config
AIRFLOW_ENDPOINT="https://airflow-dt-qual.intranet.opt/api/v1/dags/dag_qul_centreon_cert_cd/dagRuns"
AIRFLOW_AUTH="Authorization: Basic Y2VudHJlb25fdXNlcjpBenFzd3gxMl8="
HOSTGROUP_IDS=(111 118)
YESTERDAY=$(date -d "yesterday" +'%Y-%m-%d')
 
# Fichier temporaire pour accumulation des blocs JSON
tmpfile=$(mktemp)
echo "{}" > "$tmpfile"
 
for hostgroup_id in "${HOSTGROUP_IDS[@]}"; do
    query="SELECT
        DATE_FORMAT(FROM_UNIXTIME(lg.ctime), '%Y-%m-%d %H:%i:%s') AS formatted_date,
        host_name,
        address,
        service_description,
        status,
        type,
        retry,
        lg.output
    FROM centreon_storage.logs AS lg
    JOIN centreon.hostgroup_relation AS hr ON lg.host_id = hr.host_host_id
    JOIN centreon_storage.hosts h ON lg.host_id = h.host_id
    WHERE hr.hostgroup_hg_id = '$hostgroup_id'
        AND status = '2'
        AND msg_type = '0'
        AND type = '1'
        AND FROM_UNIXTIME(lg.ctime) >= '${YESTERDAY} 00:00:00'
        AND FROM_UNIXTIME(lg.ctime) <= '${YESTERDAY} 23:59:59';"
 
    result=$(mysql -B -N -e "$query" | jq -Rnc '
        [inputs | split("\t")]
        | map({
            date: .[0],
            host: .[1],
            address: .[2],
            service: .[3],
            status: (.[4] | tonumber),
            type: (.[5] | tonumber),
            retry: (.[6] | tonumber),
            output: .[7]
        })')
 
    jq --arg key "$hostgroup_id" --argjson val "$result" '. + {($key): $val}' "$tmpfile" > "${tmpfile}.new" && mv "${tmpfile}.new" "$tmpfile"
done
 
# Générer le payload final
payload=$(jq --arg date "$YESTERDAY" '. as $events | {
    conf: {
        date: $date,
        events_by_hostgroup: $events
    }
}' "$tmpfile")
 
# Envoi vers Airflow
curl -s -X POST "$AIRFLOW_ENDPOINT" \
    -H "Content-Type: application/json" \
    -H "$AIRFLOW_AUTH" \
    -d "$payload"
 
echo "Données envoyées à Airflow pour tous les hostgroups : ${HOSTGROUP_IDS[*]}"
 
# Nettoyage
rm -f "$tmpfile"
