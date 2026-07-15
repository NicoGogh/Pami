import requests
from config import config

def get_centreon_token():
    """
    Authentifie l'utilisateur Centreon via un POST JSON vers /login
    et retourne un token JWT pour les appels suivants.
    """

    # Construction de l'URL d'authentification
    url = f"{config.CENTREON_URL}/login"

    # Construction du JSON requis par l'API Centreon
    payload = {
        "security": {
            "credentials": {
                "login": config.CENTREON_LOGIN,
                "password": config.CENTREON_PASSWORD
            }
        }
    }

    headers = {
        "Content-Type": "application/json"
    }

    print("[CENTREON] Envoi de la requête d'authentification...")
    print(f"[CENTREON] URL : {url}")

    try:
        # Envoie la requête POST avec le corps JSON 
        response = requests.post(url, json=payload, headers=headers)
        print(f"[CENTREON] Code réponse : {response.status_code}")
        response.raise_for_status()

        # Affiche la réponse brute pour debug
        json_data = response.json()
        print(f"[CENTREON] Réponse JSON : {json_data}")

        # Récupère le token JWT dans la structure JSON retournée
        token = json_data.get("security", {}).get("token")

        if not token:
            raise ValueError("Token non trouvé dans la réponse Centreon.")

        print("[CENTREON] Token récupéré avec succès.")
        return token

    except Exception as e:
        print(f"[CENTREON] Erreur d'authentification : {e}")
        return None

