#!/bin/bash

# 1. Autoriser l'utilisation des alias dans le script
shopt -s expand_aliases

# 2. Définir l'alias en pointant sur le groupe spécifique du fichier
alias mysqldbrep='mysql --defaults-group-suffix=dbrep'

# --- CONFIGURATION ---
METRICS_DIR="/var/lib/centreon/metrics"
INPUT_DIR="/usr/lib/centreon/plugins/optnc/dt-cert-transport/suivi_bande_passante"

# --- GESTION DES OPTIONS ---
CUSTOM_PERIOD=""

while getopts "p:" opt; do
  case $opt in
    p) CUSTOM_PERIOD="$OPTARG" ;;
    \?) echo "Usage: $0 [-p AA_MM] fichier1.csv [fichier2.csv ...]" >&2; exit 1 ;;
  esac
done

# Décalage des arguments pour ne garder que les fichiers
shift $((OPTIND -1))

# Vérification de la présence d'arguments (fichiers)
if [ $# -eq 0 ]; then
    echo "Usage: $0 [-p AA_MM] fichier1.csv [fichier2.csv ...]"
    exit 1
fi

# --- CALCUL DES DATES ---
if [ -n "$CUSTOM_PERIOD" ]; then
    # La période a été fournie manuellement (Format attendu : AA_MM)
    OUT_YEAR="20${CUSTOM_PERIOD%_*}"
    OUT_MONTH="${CUSTOM_PERIOD#*_}"
    OUT_DATE="${OUT_YEAR}_${OUT_MONTH}"

    # Calcul des timestamps pour rrdtool
    START_TS=$(date -d "${OUT_YEAR}-${OUT_MONTH}-01" +%s)
    # Le timestamp de fin correspond au 1er du mois suivant
    END_TS=$(date -d "${OUT_YEAR}-${OUT_MONTH}-01 + 1 month" +%s)
else
    # Comportement par défaut (mois précédent)
    START_TS=$(date -d "$(date +%Y-%m-01) -1 month" +%s)
    END_TS=$(date -d "$(date +%Y-%m-01)" +%s)
    
    OUT_DATE=$(date -d "$(date +%Y-%m-01) -1 month" +"%Y_%m")
    OUT_MONTH=$(date -d "$(date +%Y-%m-01) -1 month" +"%m")
    OUT_YEAR=$(date -d "$(date +%Y-%m-01) -1 month" +"%Y")
fi

# --- BOUCLE SUR CHAQUE FICHIER D'ENTRÉE ---
for INPUT_FILE in "$@"
do
    # Reconstitution du chemin complet
    FULL_PATH="${INPUT_DIR}/${INPUT_FILE}"

    if [ ! -f "$FULL_PATH" ]; then
        echo "Erreur : Le fichier '$FULL_PATH' n'existe pas."
        continue
    fi

    # Définition du fichier de sortie
    BASENAME=$(basename "$INPUT_FILE" .csv)
    OUTPUT_FILE="${BASENAME}_${OUT_DATE}.csv"

    echo "--- Traitement de $INPUT_FILE vers $OUTPUT_FILE ---"

    # --- GÉNÉRATION DE L'EN-TÊTE HYBRIDE ---
    NB_COLS=$(head -n 1 "$FULL_PATH" | awk -F';' '{print NF}')
    
    # MODIFIÉ : On intègre link_speed en 4ème position
    DYNAMIC_HEADER="host_name;service_description;metric_name;link_speed"
    
    # MODIFIÉ : S'il y a d'autres colonnes après la 4ème, on les nomme col5, col6, etc.
    if [ "$NB_COLS" -gt 4 ]; then
        for i in $(seq 5 "$NB_COLS")
        do
            DYNAMIC_HEADER="${DYNAMIC_HEADER};col$i"
        done
    fi
    
    # Ajout des nouvelles colonnes month et year à l'en-tête
    echo "${DYNAMIC_HEADER};metric_id;max;average;month;year" > "$OUTPUT_FILE"

    # --- BOUCLE DE TRAITEMENT DES LIGNES ---
    while IFS= read -r line
    do
        line=$(echo "$line" | tr -d '\r')
        [[ -z "$line" ]] && continue

        host=$(echo "$line" | cut -d';' -f1)
        service=$(echo "$line" | cut -d';' -f2)
        metric=$(echo "$line" | cut -d';' -f3)
        link_speed=$(echo "$line" | cut -d';' -f4) # NOUVEAU : Récupération pour la lisibilité du code

        # 1. Récupération du metric_id
        METRIC_ID=$(mysqldbrep -NB centreon_storage -e \
        "SELECT m.metric_id FROM index_data i JOIN metrics m ON i.id = m.index_id \
         WHERE i.host_name = '$host' AND i.service_description = '$service' \
         AND m.metric_name = '$metric';")

        if [ -z "$METRIC_ID" ]; then
            continue
        fi

        # 2. Vérification du fichier RRD
        RRD_FILE="${METRICS_DIR}/${METRIC_ID}.rrd"

        if [ -f "$RRD_FILE" ]; then
            # 3. Extraction via rrdtool
            STATS=$(rrdtool graph /dev/null --start $START_TS --end $END_TS \
                    DEF:ds0="$RRD_FILE":value:AVERAGE \
                    VDEF:vmax=ds0,MAXIMUM \
                    VDEF:vavg=ds0,AVERAGE \
                    PRINT:vmax:"%6.2lf" \
                    PRINT:vavg:"%6.2lf" | tail -n 2)

            MAX_VAL=$(echo $STATS | awk '{print $1}')
            AVG_VAL=$(echo $STATS | awk '{print $2}')

            # Écriture de la ligne : ${line} contient déjà les 4 premières colonnes dont link_speed
            echo "${line};${METRIC_ID};${MAX_VAL};${AVG_VAL};${OUT_MONTH};${OUT_YEAR}" | tee -a "$OUTPUT_FILE"
        fi

    done < "$FULL_PATH"

    echo "--- Terminé pour $INPUT_FILE ---"
    echo ""
done
