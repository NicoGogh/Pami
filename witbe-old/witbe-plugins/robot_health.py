#!/usr/bin/env python3


import sys
import requests
import logging
import urllib3

from auth import witbe
from config import config
from utils.centreon_status import CentreonStatus
from datetime import datetime 

# === Désactivation des avertissements https  ===
urllib3.disable_warnings()

# === Configuration du logging ===
#logging.basicConfig(
#    level=logging.INFO,  # Change en DEBUG pour plus de détails
#    format="%(asctime)s [%(levelname)s] %(message)s",
#)


def get_robot_status(robot):
    """
    Vérifie les 4 indicateurs de santé d'un robot : connexion, licence, statut opérationnel et version logicielle 
    Retourne statut code (OK, WARNING, CRITICAL), nom du robot, liste de problèmes détectés
    """
    status = CentreonStatus.OK
    issues = []

    name = robot.get("name", "Inconnu")
    robot_status = robot.get("status", {}) 
	
	#logging.debug(f"Analyse du robot : {name}")

    # Vérifie si le robot est connecté 
    if robot_status.get("connection", {}).get("name") != "Available":
        status = CentreonStatus.CRITICAL
        issues.append(f"connection={robot_status['connection']['name']}")

    # Vérifie si la licence est valide 
    if robot_status.get("license", {}).get("name") != "Valid license":
        status = CentreonStatus.CRITICAL
        issues.append(f"license={robot_status['license']['name']}")

    # Vérifie s’il est bien "actif" 
    if robot_status.get("operational_status", {}).get("name") != "Active":
        status = CentreonStatus.CRITICAL
        issues.append(f"operationalStatus={robot_status['operational_status']['name']}")

    # Vérifie si le logiciel est à jour
    if robot_status.get("software", {}).get("name") != "Up to date":
        if status < CentreonStatus.WARNING:
            status = CentreonStatus.WARNING
        issues.append(f"software={robot_status['software']['name']}")

    return status, name, issues


def check_robot_health():
    """
    Vérifie l’état global des robots Witbe :
    - Récupère les robots via l’API
    - Analyse chacun avec get_robot_status()
    - Retourne un message clair pour Centreon :
        - Liste des robots actifs
        - Liste des KO avec détails
        - Date/heure du dernier contrôle
    """
	
    url = f"{config.WITBE_URL}/robots"
    headers = witbe.get_witbe_token()

    #logging.info("Connexion à l'API Witbe...")
    #logging.debug(f"URL appelée : {url}")

    try:
		#Appel de l'API Witbe
        response = requests.get(url, headers=headers, verify=False)
        response.raise_for_status()
		
		#Récupère les robots dans la réponse JSON 
        robots = response.json().get("robots", [])

        #logging.info(f"{len(robots)} robot(s) récupéré(s) depuis l’API.")
		
		#Aucun robot trouvé : problème CRITICAL 
        if not robots:
            return CentreonStatus.CRITICAL.value, f"{CentreonStatus.CRITICAL} - Aucun robot Witbe détecté"

        total = len(robots)
        ok_robots = []
        ko_robots = []
        max_status = CentreonStatus.OK
		
		#Analyse de chaque robot 
        for robot in robots:
            status, name, issues = get_robot_status(robot)

            if status == CentreonStatus.OK:
                ok_robots.append(name)
            else:
                ko_robots.append(f"{name} ({'; '.join(issues)})")

            if status > max_status:
                max_status = status
				
		# Construction du message final
        ok_list = ", ".join(ok_robots)
        ko_list = ", ".join(ko_robots)

        message = f"{max_status} - {len(ok_robots)}/{total} robots actifs : {ok_list}"
        if ko_list:
            message += f"- KO: {ko_list}"

        return max_status.value, message

    except requests.RequestException as e:
        #logging.error(f"Erreur lors de l’appel API Witbe : {e}")
        return CentreonStatus.UNKNOWN.value, f"{CentreonStatus.UNKNOWN} - Erreur API Witbe : {e}"


# === Point d'entrée ===
if __name__ == "__main__":
    #logging.info("=== Vérification de l'état des robots Witbe ===")
    code, message = check_robot_health()
    print(message)
    sys.exit(code)

