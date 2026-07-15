#!/bin/bash

# Récupérer le nom du poller à partir des paramètres
POLLER_NAME=$1

# Vérifier que le nom du poller a été fourni
if [ -z "$POLLER_NAME" ]; then
    echo "Erreur : Aucun nom de poller fourni."
    exit 1
fi

# Définir les informations de connexion CLAPI
CLAPI_USER="admin"
CLAPI_PASSWORD="8sU&x63P&x!?"
CLAPI_CMD="/usr/bin/centreon"

# Redémarrer le poller en utilisant CLAPI
${CLAPI_CMD} -u ${CLAPI_USER} -p ${CLAPI_PASSWORD} -a POLLERRESTART -v "${POLLER_NAME}"

# Vérifier si le redémarrage a réussi
if [ $? -eq 0 ]; then
    echo "Le poller ${POLLER_NAME} a été redémarré avec succès."
else
    echo "Échec du redémarrage du poller ${POLLER_NAME}."
fi

