#!/bin/bash

# Initialisation de la variable HOST_IDS
HOST_IDS=""

# Exécutez la requête SQL pour obtenir la liste des ID des hôtes à supprimer
HOST_IDS=$(mysql -u noc_ro -pnoc_ro -h localhost -D centreon -e "SELECT centreon.host.host_id, centreon_storage.hosts.name FROM centreon_storage.hosts JOIN centreon.host ON centreon.host.host_id = centreon_storage.hosts.host_id WHERE host_activate = '0' AND FROM_UNIXTIME(last_check) < DATE_SUB(NOW(), INTERVAL 6 MONTH);" | tail -n +2)

# Vérifier si la variable HOST_IDS est vide
if [ -z "$HOST_IDS" ]; then
  echo "Aucun hôte à supprimer trouvé."
else
# Suppression des hôtes via CLAPI
  while read -r host_id host_name; do
    echo "Suppression de l'hôte : $host_name"
    centreon -u  admin -p 'C3ntrE0n!202010' -o HOST -a DEL -v "$host_name"
    echo "Opération de suppression terminée pour l'hôte : $host_name"
  done <<< "$HOST_IDS"
fi
