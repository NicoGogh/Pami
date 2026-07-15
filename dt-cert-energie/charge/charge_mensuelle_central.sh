#!/bin/bash

# =========================================================
# 0. CONFIGURATION POUR CRONTAB ET DESTINATION
# =========================================================
# On force le script à se placer dans son propre répertoire pour trouver les sources
cd "$(dirname "$0")" || exit 1

# Destination souhaitée pour les rapports (standardisation de tes scripts)
OUTPUT_DIR="/var/spool/centreon"

# On définit un PATH standard pour être sûr que cron trouve les commandes
PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin

# =========================================================
# 1. INITIALISATION ET CALCUL DES DATES (Mois précédent)
# =========================================================
PREMIER_MOIS_COURANT=$(date +%Y-%m-01)
START=$(date -d "$PREMIER_MOIS_COURANT -1 month" +%s)
END=$(date -d "$PREMIER_MOIS_COURANT -1 second" +%s)

# --- CALCUL DU LABEL ANNEE_MOIS (Format: 2026_02) ---
DATE_LABEL=$(date -d "@$START" "+%Y_%m")

# NOUVEAU : Extraction de l'année et du mois
ANNEE=$(date -d "@$START" "+%Y")
MOIS=$(date -d "@$START" "+%m")

DATE_AFFICHAGE_START=$(date -d "@$START" "+%Y-%m-%d %H:%M:%S")
DATE_AFFICHAGE_END=$(date -d "@$END" "+%Y-%m-%d %H:%M:%S")

# =========================================================
# 2. DÉFINITION DES FICHIERS (Entrées et Sorties)
# =========================================================
# Entrées (Chemins relatifs au dossier du script)
FICHIER_ENTREE="redresseur_charge_metric_id.csv"
SOURCE_TEMPLATE="Charge_Moyenne_Central_template.csv"

# Sorties (Chemins absolus vers /var/spool/centreon)
FICHIER_SORTIE_RAPPORT="${OUTPUT_DIR}/rapport_charge_${DATE_LABEL}.csv"
FICHIER_SORTIE_AGGREGATION="${OUTPUT_DIR}/Charge_Moyenne_Central_${DATE_LABEL}.csv"

echo "========================================================="
echo "Analyse des données RRD du $DATE_AFFICHAGE_START au $DATE_AFFICHAGE_END"
echo "Destination : $OUTPUT_DIR"
echo "========================================================="

# =========================================================
# 3. EXTRACTION RRD ET CRÉATION DU RAPPORT
# =========================================================
echo "-> Étape 1 : Extraction des métriques Centreon..."

# MODIFIÉ : Ajout de annee et mois dans l'en-tête
echo "host_id;host_name;service_description;metric_id;max;moyenne;annee;mois" > "$FICHIER_SORTIE_RAPPORT"

# Lecture du fichier ligne par ligne
tail -n +2 "$FICHIER_ENTREE" | while IFS=';' read -r line; do
    
    # Extraction propre des colonnes
    HOSTID=$(echo "$line" | awk -F';' '{print $1}')
    HOSTNAME=$(echo "$line" | awk -F';' '{print $2}')
    SVC=$(echo "$line" | awk -F';' '{print $3}')
    METRICID=$(echo "$line" | awk -F';' '{print $4}')
    
    # Nettoyage des éventuels retours chariots Windows ou espaces
    METRICID=$(echo "$METRICID" | tr -d '\r' | xargs)
    
    # Chemin vers le fichier RRD
    RRD_FILE="/var/lib/centreon/metrics/${METRICID}.rrd"
    
    if [ -f "$RRD_FILE" ]; then
        STATS=$(rrdtool graph /dev/null --start "$START" --end "$END" \
            DEF:data="${RRD_FILE}":value:AVERAGE \
            VDEF:moy=data,AVERAGE \
            VDEF:max=data,MAXIMUM \
            PRINT:moy:"%0.2lf" \
            PRINT:max:"%0.2lf" | grep -v "0x0" | tr -d ' ')
        
        MOYENNE=$(echo "$STATS" | sed -n '1p')
        MAX=$(echo "$STATS" | sed -n '2p')
        
        # MODIFIÉ : Ajout des variables $ANNEE et $MOIS à la fin de la ligne
        echo "$HOSTID;$HOSTNAME;$SVC;$METRICID;$MAX;$MOYENNE;$ANNEE;$MOIS" >> "$FICHIER_SORTIE_RAPPORT"
        echo "   OK : $HOSTNAME (ID: $METRICID)"
    else
        echo "   ERREUR : Fichier non trouvé -> $RRD_FILE (Hôte: $HOSTNAME)"
    fi
done

# =========================================================
# 4. AGRÉGATION ET FUSION AVEC LE TEMPLATE
# =========================================================
echo "========================================================="
echo "-> Étape 2 : Agrégation des charges centrales..."

# 1. Création d'un index rapide pour la recherche
awk -F';' 'NR > 1 {print $2 ";" $6}' "$FICHIER_SORTIE_RAPPORT" > mapping.tmp

# MODIFIÉ : Ajout de annee et mois dans l'en-tête
echo "CENTRAL;CENTRE;Host1;@IP1;CHARGE_MOYENNE_HOST1;HOST2;@IP2;CHARGE_MOYENNE_HOST2;CHARGE MOYENNE;annee;mois" > "$FICHIER_SORTIE_AGGREGATION"

# On traite le reste du fichier template
tail -n +2 "$SOURCE_TEMPLATE" | while IFS=';' read -r COL1 COL2 COL3 COL4 COL5 COL6 COL7; do

    # Calcul de la moyenne totale pour cette ligne
    MOY_H1=$(grep -i "^$COL3;" mapping.tmp | cut -d';' -f2)
    MOY_H2=$(grep -i "^$COL5;" mapping.tmp | cut -d';' -f2)

    # On additionne
    TOTAL_MOY=$(awk -v h1="${MOY_H1:-0}" -v h2="${MOY_H2:-0}" 'BEGIN {print h1 + h2}')

    # MODIFIÉ : Ajout des variables $ANNEE et $MOIS à la fin de la ligne
    echo "$COL1;$COL2;$COL3;$COL4;${MOY_H1:-0};$COL5;$COL6;${MOY_H2:-0};$TOTAL_MOY;$ANNEE;$MOIS" >> "$FICHIER_SORTIE_AGGREGATION"
done

# Nettoyage du fichier temporaire
rm mapping.tmp

echo "========================================================="
echo "Traitement terminé avec succès !"
echo "Les résultats sont disponibles dans : $OUTPUT_DIR"
echo " - $FICHIER_SORTIE_RAPPORT"
echo " - $FICHIER_SORTIE_AGGREGATION"
