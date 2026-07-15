#!/bin/bash
###############################################################################
# Centreon plugin — VIAVI smartOTU (API HTTP)
#
# Usage:
#   viavi_smartotu_disco.sh --disco-format
#   viavi_smartotu_disco.sh --disco-show   --host <IP> --credentials <user:pass>
#                           [--port <port>] [--proto <http|https>]
#                           [--start <n>] [--count <n>] [--timeout <s>]
#   viavi_smartotu_disco.sh --check        --host <IP> --credentials <user:pass>
#                           --opticalport <N>
#                           [--port <port>] [--proto <http|https>] [--timeout <s>]
#
# Options:
#   --disco-format              Retourne le format XML des elements decouverts
#   --disco-show                Lance la decouverte et retourne les resultats XML
#   --check                     Controle l'etat d'un port optique (style Nagios)
#   --host <IP>                 Adresse IP ou hostname du boitier VIAVI smartOTU
#   --credentials <user:pass>   Identifiants Basic Auth (defaut : admin:password)
#   --opticalport <N>           Numero du port optique a controler (mode --check)
#   --port <port>               Port HTTP (defaut : 80)
#   --proto <http|https>        Protocole (defaut : http)
#   --start <n>                 Premier port a recuperer (defaut : 1)
#   --count <n>                 Nombre de ports a recuperer (defaut : 50)
#   --timeout <secondes>        Timeout curl en secondes (defaut : 10)
#   --help                      Affiche cette aide
#
# Codes retour Nagios (mode --check) :
#   0 = OK       severity 1, type NONE — pas d'alarme
#   1 = WARNING  severity 2           — alarme mineure
#   2 = CRITICAL severity 3 ou +      — alarme majeure/critique
#   3 = UNKNOWN  erreur de connexion ou reponse invalide
#
# Dependances :
#   - curl
#   - python3
#
###############################################################################

# ---------------------------------------------------------------------------
# Valeurs par defaut
# ---------------------------------------------------------------------------
HOST=""
CREDENTIALS="admin:password"
PORT=80
PROTO="http"
START=1
COUNT=50
TIMEOUT=10
OPTICALPORT=""
MODE=""

# ---------------------------------------------------------------------------
# Fonctions utilitaires
# ---------------------------------------------------------------------------

usage() {
    cat <<EOF
Usage: $(basename "$0") [OPTIONS]

Options:
  --disco-format              Retourne le format XML des elements decouverts
  --disco-show                Lance la decouverte via API HTTP
  --check                     Controle l'etat d'un port optique (style Nagios)
  --host <IP>                 Adresse IP ou hostname du boitier VIAVI smartOTU
  --credentials <user:pass>   Identifiants Basic Auth (defaut : admin:password)
  --opticalport <N>           Numero du port optique a controler (mode --check)
  --port <port>               Port HTTP (defaut : 80)
  --proto <http|https>        Protocole (defaut : http)
  --start <n>                 Premier port (defaut : 1)
  --count <n>                 Nombre de ports (defaut : 50)
  --timeout <secondes>        Timeout curl (defaut : 10)
  --help                      Affiche cette aide

Exemples:
  $(basename "$0") --disco-format
  $(basename "$0") --disco-show --host 10.246.22.225 --credentials admin:password
  $(basename "$0") --disco-show --host 10.246.22.225 --credentials admin:secret --count 100
  $(basename "$0") --disco-show --host 10.246.22.225 --credentials admin:password --proto https --port 443
  $(basename "$0") --check     --host 10.246.22.225 --credentials admin:password --opticalport 2
EOF
    exit 0
}

check_dependencies() {
    local missing=0
    for cmd in curl python3; do
        if ! command -v "$cmd" &>/dev/null; then
            echo "ERREUR: commande '$cmd' introuvable." >&2
            missing=1
        fi
    done
    [ "$missing" -eq 1 ] && exit 1
}

# ---------------------------------------------------------------------------
# Mode --disco-format
# ---------------------------------------------------------------------------

disco_format() {
    cat <<'EOF'
<?xml version="1.0" encoding="utf-8"?>
<data>
  <element>port</element>
  <element>name</element>
</data>
EOF
}

# ---------------------------------------------------------------------------
# Mode --disco-show
# ---------------------------------------------------------------------------

disco_show() {
    if [ -z "$HOST" ]; then
        echo "ERREUR: --host est obligatoire pour --disco-show" >&2
        exit 1
    fi

    check_dependencies

    local url="${PROTO}://${HOST}:${PORT}/api/ports/?start=${START}&count=${COUNT}"

    # Encodage Base64 des credentials pour l'en-tete Authorization
    local b64_creds
    b64_creds=$(echo -n "${CREDENTIALS}" | base64)

    # Appel API HTTP
    local http_response
    http_response=$(curl \
        --silent \
        --show-error \
        --max-time "${TIMEOUT}" \
        --insecure \
        -X GET \
        -H "Authorization: Basic ${b64_creds}" \
        -H "Content-Type: application/json" \
        -H "Accept: application/json" \
        "${url}" 2>&1)

    local curl_rc=$?
    if [ "$curl_rc" -ne 0 ]; then
        echo "ERREUR: Echec de la requete HTTP vers ${url} (code curl: ${curl_rc})" >&2
        echo "Detail: ${http_response}" >&2
        exit 1
    fi

    # Parse JSON et generation du XML
    # On passe la reponse en argument pour eviter les conflits stdin/heredoc
    python3 -c "
import sys, json, html

raw = sys.argv[1]

try:
    data = json.loads(raw)
except json.JSONDecodeError as e:
    print('ERREUR: Reponse JSON invalide : ' + str(e), file=sys.stderr)
    sys.exit(1)

links = data.get('linkList', [])

if not links:
    print('ERREUR: Aucun port trouve (linkList vide ou absente).', file=sys.stderr)
    sys.exit(1)

print('<data>')

for entry in links:
    port_number  = str(entry.get('portNumber', ''))
    name         = entry.get('name', '')
    is_monitored = entry.get('isMonitored', False)

    # On ne conserve que les ports surveilles
    if not is_monitored:
        continue

    print('  <label port=\"' + html.escape(port_number) + '\" name=\"' + html.escape(name) + '\"/>')

print('</data>')
" "${http_response}"

    local py_rc=$?
    if [ "$py_rc" -ne 0 ]; then
        exit 1
    fi
}

# ---------------------------------------------------------------------------
# Mode --check  : controle Nagios d'un port optique
#
# Mapping severity -> etat Nagios :
#   severity 1 + type NONE  =>  OK       (rc=0)
#   severity 1 + type !=NONE=>  WARNING  (rc=1)  alarme mineure inattendue
#   severity 2              =>  WARNING  (rc=1)
#   severity >= 3           =>  CRITICAL (rc=2)
#   autre / erreur          =>  UNKNOWN  (rc=3)
# ---------------------------------------------------------------------------

check_port() {
    if [ -z "$HOST" ]; then
        echo "UNKNOWN: --host est obligatoire pour --check"
        exit 3
    fi
    if [ -z "$OPTICALPORT" ]; then
        echo "UNKNOWN: --opticalport est obligatoire pour --check"
        exit 3
    fi
    if ! [[ "$OPTICALPORT" =~ ^[0-9]+$ ]]; then
        echo "UNKNOWN: --opticalport doit etre un entier positif (recu: '${OPTICALPORT}')"
        exit 3
    fi

    check_dependencies

    local url="${PROTO}://${HOST}:${PORT}/api/ports/${OPTICALPORT}/alarms/"
    local b64_creds
    b64_creds=$(echo -n "${CREDENTIALS}" | base64)

    local http_response
    http_response=$(curl \
        --silent \
        --show-error \
        --max-time "${TIMEOUT}" \
        --insecure \
        -X GET \
        -H "Authorization: Basic ${b64_creds}" \
        -H "Content-Type: application/json" \
        -H "Accept: application/json" \
        "${url}" 2>&1)

    local curl_rc=$?
    if [ "$curl_rc" -ne 0 ]; then
        echo "UNKNOWN: Echec de la requete HTTP vers ${url} (curl rc=${curl_rc}) - ${http_response}"
        exit 3
    fi

    # Parsing JSON et decision via python3
    python3 -c "
import sys, json

raw      = sys.argv[1]
opt_port = sys.argv[2]

try:
    data = json.loads(raw)
except json.JSONDecodeError as e:
    print('UNKNOWN: Reponse JSON invalide : ' + str(e))
    sys.exit(3)

severity     = data.get('severity', -1)
alarm_type   = data.get('type', 'UNKNOWN')
cause        = data.get('probableCause', '')
distance     = data.get('distance', 0)
timestamp    = data.get('timestamp', 0)

# Construction du message de sortie
info = 'port={} severity={} type={}'.format(opt_port, severity, alarm_type)
if cause:
    info += ' cause=\"{}\"'.format(cause)
if distance:
    info += ' distance={}m'.format(distance)

# Perfdata
perf = '|severity={}'.format(severity)

# Mapping severity -> etat Nagios
#if severity == 1 and alarm_type == 'NONE':
if severity == 0 or alarm_type == 'NONE':
#    print('OK: Aucune alarme sur le port {} - {}{}'.format(opt_port, info, perf))
    print('OK: Aucune alarme sur le port {}'.format(opt_port))
    sys.exit(0)
elif severity == 1 and alarm_type != 'NONE':
    print('WARNING: Alarme mineure sur le port {} - {}{}'.format(opt_port, info, perf))
    sys.exit(1)
elif severity == 2:
    print('WARNING: Alarme sur le port {} - {}{}'.format(opt_port, info, perf))
    sys.exit(1)
elif severity >= 3:
    print('CRITICAL: Alarme critique sur le port {} - {}{}'.format(opt_port, info, perf))
    sys.exit(2)
else:
    print('UNKNOWN: Severite inconnue ({}) sur le port {} - {}{}'.format(severity, opt_port, info, perf))
    sys.exit(3)
" "${http_response}" "${OPTICALPORT}"

    # On propage le code retour python (0/1/2/3)
    exit "${PIPESTATUS[0]}"
}

# ---------------------------------------------------------------------------
# Parsing des arguments
# ---------------------------------------------------------------------------

if [ "$#" -eq 0 ]; then
    usage
fi

while [ "$#" -gt 0 ]; do
    case "$1" in
        --disco-format)
            MODE="format"
            shift
            ;;
        --disco-show)
            MODE="show"
            shift
            ;;
        --check)
            MODE="check"
            shift
            ;;
        --host)
            HOST="$2"
            shift 2
            ;;
        --credentials)
            CREDENTIALS="$2"
            shift 2
            ;;
        --opticalport)
            OPTICALPORT="$2"
            shift 2
            ;;
        --port)
            PORT="$2"
            shift 2
            ;;
        --proto)
            PROTO="$2"
            shift 2
            ;;
        --start)
            START="$2"
            shift 2
            ;;
        --count)
            COUNT="$2"
            shift 2
            ;;
        --timeout)
            TIMEOUT="$2"
            shift 2
            ;;
        --help|-h)
            usage
            ;;
        *)
            echo "Option inconnue : $1" >&2
            usage
            ;;
    esac
done

# ---------------------------------------------------------------------------
# Execution selon le mode
# ---------------------------------------------------------------------------

case "$MODE" in
    format)
        disco_format
        ;;
    show)
        disco_show
        ;;
    check)
        check_port
        ;;
    *)
        echo "ERREUR: --disco-format, --disco-show ou --check est requis." >&2
        usage
        ;;
esac

