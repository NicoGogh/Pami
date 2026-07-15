#!/usr/bin/env python3
import csv
import requests

# Configuration
centreon_url = "https://sli-centreon-c1-qul.intranet.opt"
login_endpoint = "/centreon/api/latest/login"
submit_result_endpoint = "/centreon/api/latest/monitoring/resources"
logout_endpoint = "/centreon/api/latest/logout"

username = "admin"  # Remplacez par votre nom d'utilisateur
password = "hZ?1TLTu2YAp"  # Remplacez par votre mot de passe

# Fonction pour se connecter et récupérer le token
def get_auth_token():
    login_url = f"{centreon_url}{login_endpoint}"
    credentials = {"security": {"credentials": {"login": username, "password": password}}}
    response = requests.post(login_url, json=credentials)
    response.raise_for_status()
    return response.json()["security"]["token"]

# Fonction pour soumettre un résultat à un service ou un hôte
def submit_result(auth_token, resource_type, resource_id, status, output, performance_data=None):
    headers = {"X-AUTH-TOKEN": auth_token}
    data = {
        "resources": [
            {
                "type": resource_type,
                "id": resource_id,
                "status": status,
                "output": output,
                "performance_data": performance_data
            }
        ]
    }
    submit_url = f"{centreon_url}{submit_result_endpoint}"
    response = requests.post(submit_url, json=data, headers=headers)
    response.raise_for_status()

# Fonction pour se déconnecter
def logout(auth_token):
    headers = {"X-AUTH-TOKEN": auth_token}
    logout_url = f"{centreon_url}{logout_endpoint}"
    response = requests.post(logout_url, headers=headers)
    response.raise_for_status()

# Lecture du fichier CSV et soumission des résultats
def update_statuses_from_csv(csv_file_path):
    auth_token = get_auth_token()
    with open(csv_file_path, newline='') as csvfile:
        reader = csv.DictReader(csvfile)
        for row in reader:
            resource_type = row['type']  # "host" ou "service"
            resource_id = int(row['id'])
            status = int(row['status'])  # 0, 1, 2, ou 3
            output = row['output']
            performance_data = row.get('performance_data')  # Si la colonne existe

            submit_result(auth_token, resource_type, resource_id, status, output, performance_data)

    logout(auth_token)

# Chemin du fichier CSV (mis à jour selon votre environnement)
csv_file_path = '/tmp/services_id_qul-state-output.csv'
update_statuses_from_csv(csv_file_path)

