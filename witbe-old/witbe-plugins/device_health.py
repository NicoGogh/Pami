#!/usr/bin/env python3

import sys
import requests
import logging
import urllib3
from datetime import datetime

from auth import witbe
from config import config
from utils.centreon_status import CentreonStatus

# === Désactivation des avertissements TLS ==
urllib3.disable_warnings()

# === Configuration du logging (désactivé sauf en DEBUG) ===
#logging.basicConfig(
#   level=logging.WARNING,  # Mets DEBUG si besoin de logs pendant les tests
#   format="%(asctime)s [%(levelname)s] %(message)s",
#)


def get_device_status(device):
    """
    Vérifie les indicateurs d’un device Witbe :
    - Est-il opérationnel (status.operational_status == "Active") ?
    - Est-il verrouillé (locked == True) ?

    Retourne :
    - le code Centreon
    - le nom du device
    - les problèmes détectés
    """
    status = CentreonStatus.OK
    issues = []

    name = device.get("name", "Inconnu")
    locked = device.get("locked", False)
    locked_by = device.get("locked_by", "inconnu")
    operational = device.get("status", {}).get("operational_status", {}).get("name", "Unknown")

    # logging.debug(f"Analyse du device : {name}")

    if operational != "Active":
        status = CentreonStatus.CRITICAL
        issues.append(f"operationalStatus={operational}")

    #Si le device est vérouillé = WARNING 
    if locked:
        issues.append(f"Locked=true by {locked_by}")
        if status < CentreonStatus.WARNING:
            status = CentreonStatus.WARNING

    return status, name, issues


def check_device_health():
    """
    Fonction principale :
    - Appelle l'API Witbe pour récupérer les devices
    - Vérifie l'état de chaque device
    - Retourne un message pour Centreon
    """
    url = f"{config.WITBE_URL}/devices"
    headers = witbe.get_witbe_token()

    try:
        response = requests.get(url, headers=headers, verify=False)
        response.raise_for_status()

        devices = response.json().get("devices", [])

        if not devices:
            return CentreonStatus.CRITICAL.value, f"{CentreonStatus.CRITICAL} - Aucun device Witbe détecté"

        total = len(devices)
        ok_count = 0
        max_status = CentreonStatus.OK

        ok_devices = []
        ko_devices = []

        # Analyse de chaque device
        for device in devices:
            status, name, issues = get_device_status(device)

            if status == CentreonStatus.OK:
                ok_count += 1
                ok_devices.append(name)
            else:
                ko_devices.append(f"{name} ({'; '.join(issues)})")

            if status > max_status:
                max_status = status

        # On prépare les listes pour le message final
        ok_list = ", ".join(ok_devices)
        ko_list = ", ".join(ko_devices)

        # Message principal
        if ko_list:
            message = f"{max_status} - {ok_count}/{total} devices actifs : {ok_list} - Hors service : {ko_list}"
        else:
            message = f"{CentreonStatus.OK} - {ok_count}/{total} devices actifs : {ok_list}"

        return max_status.value, message

    except requests.RequestException as e:
        #logging.error(f"Erreur API Witbe (devices) : {e}")
        return CentreonStatus.UNKNOWN.value, f"{CentreonStatus.UNKNOWN} - Erreur API Witbe (devices) : {e}"


# === Point d'entrée ===
if __name__ == "__main__":
    # logging.info("=== Vérification de l'état des devices Witbe ===")
    code, message = check_device_health()
    print(message)
    sys.exit(code)

