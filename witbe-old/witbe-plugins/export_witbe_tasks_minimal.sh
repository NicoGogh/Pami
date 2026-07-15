#!/bin/bash

# === CONFIGURATION ===
MAESTRO_URL="https://opt-nc.cloud.witbe.net"
PROXY_URL="http://srv-proxy.intranet.opt:3128"
EMAIL="api@witbe.net"
PASSWORD="apiwitbe"

# === AUTHENTIFICATION ===
echo "🔐 Authentification en cours..."
TOKEN=$(curl -x "$PROXY_URL" -k -s -H "Content-Type: application/json" \
  -d '{"email":"'"$EMAIL"'","password":"'"$PASSWORD"'"}' \
  "$MAESTRO_URL/api/v1/sessions" | jq -r '.authentication_token')

if [[ "$TOKEN" == "null" || -z "$TOKEN" ]]; then
  echo "❌ Échec de l'authentification."
  exit 1
fi
echo "✅ Token récupéré : $TOKEN"

# === RÉCUPÉRATION DES TÂCHES (UUID + nom uniquement) ===
echo "📦 Récupération des tâches (UUID + nom)..."
curl -x "$PROXY_URL" -k -s -H "Content-Type: application/json" \
  "$MAESTRO_URL/api/v1/tasks?authentication_token=$TOKEN" | \
  jq '[.tasks[] | {uuid: .uuid, name: .name}]' > tasks_minimal.json

echo "📁 Export terminé : tasks_minimal.json"

