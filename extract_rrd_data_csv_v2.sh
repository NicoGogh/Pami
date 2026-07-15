#!/bin/bash

# Configuration des paramètres par défaut
HOST_GROUP=""
HOST_PATTERN="%"
SERVICE_PATTERN="%"
EMAIL_RECIPIENT=""
DB_USER="noc_ro"
DB_PASS="noc_ro"
DB_NAME="centreon"

# Parsing des arguments
while [[ "$#" -gt 0 ]]; do
  case $1 in
    --group)
      HOST_GROUP="$2"
      shift 2
      ;;
    --host-pattern)
      HOST_PATTERN="$2"
      shift 2
      ;;
    --service-pattern)
      SERVICE_PATTERN="$2"
      shift 2
      ;;
    --email)
      EMAIL_RECIPIENT="$2"
      shift 2
      ;;
    *)
      echo "Usage: $0 --group <host_group> --host-pattern '<host_filter>' --service-pattern '<service_filter>' --email <recipient>"
      exit 1
      ;;
  esac
done

# Vérification des paramètres obligatoires
if [[ -z "$HOST_GROUP" || -z "$EMAIL_RECIPIENT" ]]; then
  echo "Erreur: Vous devez spécifier un groupe d'hôtes avec --group et un destinataire avec --email."
  exit 1
fi

# Définition des dates pour extraction (mois précédent)
MONTH=$(date --date="last month" +"%m")
YEAR=$(date --date="last month" +"%Y")
START_DATE="${YEAR}-${MONTH}-01 00:00:00"
END_DATE=$(date -d "$START_DATE +1 month -1 second" +"%Y-%m-%d %H:%M:%S")

# Convertir en timestamp UNIX
START_TS=$(date -d "$START_DATE" +"%s")
END_TS=$(date -d "$END_DATE" +"%s")

# Nom du fichier de sortie
CSV_FILE="data_report_${HOST_GROUP}_${MONTH}_${YEAR}.csv"

# Requête SQL pour récupérer les fichiers RRD
SQL_QUERY="SELECT 
    h.host_name, 
    s.service_description, 
    m.metric_name,
    m.metric_id AS rrd_filename, 
    CONCAT('/var/lib/centreon/metrics/', m.metric_id, '.rrd') AS rrd_path
FROM 
    centreon.host h
JOIN
    centreon.hostgroup_relation hgr ON hgr.host_host_id = h.host_id
JOIN 
    centreon.host_service_relation hsr ON h.host_id = hsr.host_host_id
JOIN 
    centreon.service s ON hsr.service_service_id = s.service_id
JOIN 
    centreon_storage.index_data i ON s.service_id = i.service_id
JOIN 
    centreon_storage.metrics m ON i.id = m.index_id
WHERE 
    hgr.hostgroup_hg_id = (SELECT hg_id FROM centreon.hostgroup WHERE hg_name = '$HOST_GROUP')
    AND h.host_name LIKE '$HOST_PATTERN'
    AND s.service_description LIKE '$SERVICE_PATTERN'
    AND h.host_activate = '1'
    AND h.host_register = '1'
ORDER BY 
    h.host_name;"

echo "Extraction des données..."
mysql -u "$DB_USER" -p"$DB_PASS" -D "$DB_NAME" -e "$SQL_QUERY" > temp_rrd_list.txt

# Vérifier si la requête SQL a retourné des résultats
if [[ ! -s temp_rrd_list.txt ]]; then
  echo "Erreur: Aucune donnée trouvée."
  exit 1
fi

# En-tête du fichier CSV
echo "Equipement,Service,Metric_Name,Fichier_RRD,Chemin_RRD,Moyenne_${MONTH}_${YEAR},Min_${MONTH}_${YEAR},Max_${MONTH}_${YEAR},P95_${MONTH}_${YEAR},P98_${MONTH}_${YEAR}" > "$CSV_FILE"

# Traitement des RRD
tail -n +2 temp_rrd_list.txt | while IFS=$'\t' read -r EQUIPMENT SERVICE METRIC_NAME RRD_FILE RRD_PATH; do
  if [[ -f "$RRD_PATH" ]]; then
    # Fichier temporaire pour stocker les valeurs valides
    TEMP_FILE=$(mktemp)

    # Extraction des données valides en filtrant les -nan
    rrdtool fetch "$RRD_PATH" AVERAGE --start "$START_TS" --end "$END_TS" 2>/dev/null | awk '{if ($2 != "-nan") print $2}' > "$TEMP_FILE"

    # Vérifier si le fichier contient des données valides
    if [[ ! -s "$TEMP_FILE" ]]; then
      echo "$EQUIPMENT,$SERVICE,$METRIC_NAME,$RRD_FILE,$RRD_PATH,Aucune donnée,Aucune donnée,Aucune donnée,Aucune donnée,Aucune donnée" >> "$CSV_FILE"
      rm "$TEMP_FILE"
      continue
    fi

    # Calcul des statistiques
    STATS=$(awk '
    BEGIN {sum=0; count=0; min=""; max=""; p95=""; p98=""; sorted_values[0]=0;}
    {
        sum+=$1;
        count++;
        if (min=="" || $1<min) min=$1;
        if (max=="" || $1>max) max=$1;
        sorted_values[count] = $1;
    }
    END {
        if (count > 0) {
            # Calcul de la moyenne
            avg = sum / count;

            # Tri des valeurs pour les percentiles
            asort(sorted_values);
            index95 = int(0.95 * count);
            index98 = int(0.98 * count);
            p95 = sorted_values[index95];
            p98 = sorted_values[index98];

            printf "%.2f,%.2f,%.2f,%.2f,%.2f", avg, min, max, p95, p98;
        } else {
            print "Aucune donnée,Aucune donnée,Aucune donnée,Aucune donnée,Aucune donnée";
        }
    }' "$TEMP_FILE")

    # Nettoyage du fichier temporaire
    rm "$TEMP_FILE"

    # Ajouter les résultats au CSV
    echo "$EQUIPMENT,$SERVICE,$METRIC_NAME,$RRD_FILE,$RRD_PATH,$STATS" >> "$CSV_FILE"
  else
    echo "$EQUIPMENT,$SERVICE,$METRIC_NAME,$RRD_FILE,$RRD_PATH,Fichier introuvable,Fichier introuvable,Fichier introuvable,Fichier introuvable,Fichier introuvable" >> "$CSV_FILE"
  fi
done

# Suppression du fichier temporaire
rm temp_rrd_list.txt

echo "Extraction terminée ! Résultats enregistrés dans $CSV_FILE"

# Configuration de l'email
TO_EMAIL="$EMAIL_RECIPIENT"
SUBJECT="Rapport de Données - $HOST_GROUP - $(date --date="last month" +"%B %Y")"
BODY="Bonjour,\n\nVeuillez trouver ci-joint le rapport de données pour le groupe d'hôtes '$HOST_GROUP'.\n\nCordialement,\nNOC - OPT"

# Envoi de l'email si le fichier CSV existe
if [[ -f "$CSV_FILE" ]]; then
  echo -e "$BODY" | mailx -s "$SUBJECT" -a "$CSV_FILE" "$TO_EMAIL"
  echo "Email envoyé à $TO_EMAIL."
  
  # Suppression du fichier CSV après envoi
  rm -f "$CSV_FILE"
  echo "Fichier CSV supprimé : $CSV_FILE"
else
  echo "Erreur: Le fichier $CSV_FILE n'existe pas, email non envoyé."
fi
