#!/bin/bash

# Configuration de la connexion MySQL
DB_USER="noc_ro"
DB_PASS="noc_ro"
DB_NAME="centreon"

# Vérifier si les arguments ont été passés
if [[ -n "$1" && -n "$2" ]]; then
    # Si les arguments sont fournis, on les utilise comme période
    START_DATE="$1"
    END_DATE="$2"
else
    # Si aucun argument, on prend le mois précédent
    MONTH=$(date --date="last month" +"%m")
    YEAR=$(date --date="last month" +"%Y")

    # Déterminer le premier et le dernier jour du mois précédent
    START_DATE="${YEAR}-${MONTH}-01 00:00:00"
    END_DATE=$(date -d "$START_DATE +1 month -1 second" +"%Y-%m-%d %H:%M:%S")
fi

# Convertir les dates en timestamp UNIX pour `rrdtool fetch`
START_TS=$(date -d "$START_DATE" +"%s")
END_TS=$(date -d "$END_DATE" +"%s")

# Nom du fichier de sortie CSV avec date du mois traité
MONTH_LABEL=$(date -d "$START_DATE" +"%m_%Y")
CSV_FILE="traffic_data_${MONTH_LABEL}.csv"

# Exécuter la requête SQL et récupérer les fichiers RRD
SQL_QUERY="
SELECT 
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
    hgr.hostgroup_hg_id = '8'
    AND h.host_name LIKE 'LCE-%'
    AND s.service_description LIKE '%traffic%'
    AND h.host_activate = '1'
    AND h.host_register = '1'
ORDER BY 
    h.host_name;"

echo "Extraction des données..."
mysql -u "$DB_USER" -p"$DB_PASS" -D "$DB_NAME" -e "$SQL_QUERY" > temp_rrd_list.txt

# Vérifier si la requête a renvoyé des données
if [[ ! -s temp_rrd_list.txt ]]; then
    echo "Erreur : Aucune donnée récupérée depuis la base de données."
    exit 1
fi

# En-tête du fichier CSV avec la nouvelle colonne Numéro_LS
echo "Equipement,Numero_LS,Service,Metric_Name,Fichier_RRD,Chemin_RRD,Moyenne_${MONTH_LABEL},Min_${MONTH_LABEL},Max_${MONTH_LABEL},P95_${MONTH_LABEL},P98_${MONTH_LABEL}" > "$CSV_FILE"

# Lire chaque ligne du fichier temporaire et traiter les RRD
tail -n +2 temp_rrd_list.txt | while IFS=$'\t' read -r EQUIPMENT SERVICE METRIC_NAME RRD_FILE RRD_PATH; do
    if [[ -f "$RRD_PATH" ]]; then
        # Extraire le numéro de la LS depuis le nom de l'équipement
        NUMERO_LS=$(echo "$EQUIPMENT" | cut -d '-' -f2)

        # Fichier temporaire pour stocker les valeurs valides
        TEMP_FILE=$(mktemp)

        # Extraire les valeurs en filtrant les -nan et limitant à la bonne période
        rrdtool fetch "$RRD_PATH" AVERAGE --start "$START_TS" --end "$END_TS" 2>/dev/null | awk '{if ($2 != "-nan") print $2}' > "$TEMP_FILE"

        # Vérifier si des données sont valides
        if [[ ! -s "$TEMP_FILE" ]]; then
            echo "$EQUIPMENT,$NUMERO_LS,$SERVICE,$METRIC_NAME,$RRD_FILE,$RRD_PATH,Aucune donnée,Aucune donnée,Aucune donnée" >> "$CSV_FILE"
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

        # Supprimer le fichier temporaire
        rm "$TEMP_FILE"

        # Ajouter les résultats au CSV avec le Numéro_LS
        echo "$EQUIPMENT,$NUMERO_LS,$SERVICE,$METRIC_NAME,$RRD_FILE,$RRD_PATH,$STATS" >> "$CSV_FILE"
    else
        echo "$EQUIPMENT,$NUMERO_LS,$SERVICE,$METRIC_NAME,$RRD_FILE,$RRD_PATH,Fichier introuvable,Fichier introuvable,Fichier introuvable" >> "$CSV_FILE"
    fi
done

# Nettoyage du fichier temporaire
rm temp_rrd_list.txt

echo "Extraction terminée ! Résultats enregistrés dans $CSV_FILE"

# Configuration de l'email de destination
TO_EMAIL="jacques.vuvant@opt.nc"
CC_EMAIL="DT-CSNO-Admin@opt.nc"  # Mettre "" si aucune copie souhaitée
SUBJECT="Rapport de Trafic LCE - $(date --date="last month" +"%B %Y")"
BODY="Bonjour,\n\nVeuillez trouver ci-joint le rapport de trafic LCE du mois dernier.\n\nCordialement,\nNOC - OPT"

# Vérifier si le fichier CSV a été généré
if [[ -f "$CSV_FILE" ]]; then
    if [[ -n "$CC_EMAIL" ]]; then
        echo -e "$BODY" | mailx -s "$SUBJECT" -a "$CSV_FILE" -c "$CC_EMAIL" "$TO_EMAIL"
        echo "Email envoyé à $TO_EMAIL avec $CC_EMAIL en copie."
    else
        echo -e "$BODY" | mailx -s "$SUBJECT" -a "$CSV_FILE" "$TO_EMAIL"
        echo "Email envoyé à $TO_EMAIL."
    fi

    # Supprimer le fichier CSV après envoi
    rm -f "$CSV_FILE"
    echo "Fichier CSV supprimé : $CSV_FILE"
else
    echo "Erreur : Le fichier $CSV_FILE n'existe pas, email non envoyé."
fi