#!/usr/bin/env python3

import sys
import os
sys.path.append(os.path.dirname(os.path.dirname(__file__)))
import requests
from config import config

def get_witbe_token():
    """
    Authentifie l'utilisateur Witbe via l'API /sessions
    et retourne un token d'accès.
    """
    # Construction de l'URL d'authentification
    url = f"{config.WITBE_URL}/sessions"

    # Corps JSON attendu par l'API Witbe
    payload = {
        "admin_user": {
            "email": config.WITBE_EMAIL,
            "password": config.WITBE_PASSWORD
        }
    }

    #print("[WITBE] Envoi de la requête d'authentification...")
    #print(f"[WITBE] URL : {url}")

    try:
        # Envoi de la requête POST avec les identifiants et le proxy si défini
        response = requests.post(url, json=payload)
       #print(f"[WITBE] Requête envoyée. Code réponse : {response.status_code}")

        # Lève une exception si la réponse est une erreur HTTP
        response.raise_for_status()

        # Extraction du contenu JSON de la réponse
        json_data = response.json()
        #print(f"[WITBE] Réponse JSON : {json_data}")

        # Récupération du token depuis le champ correct
        token = json_data.get("authentication_token")
        if not token:
            raise ValueError("Token non trouvé dans la réponse (clé 'authentication_token' manquante).")

        #print("[WITBE] Token récupéré avec succès.")
        return {"Authorization": f"Bearer {token}"}

    except Exception as e:
        #print(f"[WITBE] Erreur d'authentification : {e}")
        return None

if __name__ == "__main__":
    print(get_witbe_token())

