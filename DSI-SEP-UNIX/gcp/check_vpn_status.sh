#!/bin/bash

CONTAINER_IMAGE="docker.io/google/cloud-sdk:stable"
LOCAL_SECRETS_DIR="/usr/lib/centreon/plugins/optnc/DSI-SEP-UNIX/gcp/secrets"

# Vérification des arguments
if [ "$#" -ne 3 ]; then
  echo "CRITICAL - missing parameters"
  exit 2
fi

PROJECT_ID="$1"
VPN_NAME="$2"
REGION="$3"

# Commande Podman
podman run --rm \
  -v "${LOCAL_SECRETS_DIR}:/secrets" \
  "${CONTAINER_IMAGE}" \
  bash -c "
    # Authentification avec le compte de service
    gcloud auth activate-service-account --quiet --key-file="/secrets/service_account.json" > /dev/null 2>&1

    # Vérification du statut du tunnel VPN
    TUNNEL_STATUS=\$(gcloud compute vpn-tunnels list --project=${PROJECT_ID} --filter=\"name=${VPN_NAME} AND region:${REGION}\" --format=\"value(status)\")

    if [ \"\$TUNNEL_STATUS\" == \"ESTABLISHED\" ]; then
      echo \"OK - VPN ${VPN_NAME} in region ${REGION} is established.\"
      exit 0
    else
      echo \"CRITICAL - VPN ${VPN_NAME} in region ${REGION} is \${TUNNEL_STATUS:-UNKNOWN}\"
      exit 2
    fi
  "

