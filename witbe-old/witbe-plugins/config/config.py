import os

# === Fonction pour charger un fichier .env ===
def load_env():
    """
    Charge les variables d'environnement depuis un fichier .env situé
    à la racine du projet.
    """
    # Chemin vers le fichier .env
    current_dir = os.path.dirname(os.path.abspath(__file__))  # dossier de config.py
    env_path = os.path.abspath(os.path.join(current_dir, "..", ".env"))

    try:
        with open(env_path, "r") as f:
            for line in f:
                line = line.strip()
                if line and not line.startswith("#") and "=" in line:
                    key, value = line.split("=", 1)
                    os.environ[key.strip()] = value.strip()
    except FileNotFoundError:
        print(f"[CONFIG] Aucun fichier .env trouvé à : {env_path}, chargement ignoré.")

# On exécute le chargement automatique
load_env()

# === Variables pour l'API Witbe ===
WITBE_EMAIL = os.getenv("WITBE_EMAIL")
WITBE_PASSWORD = os.getenv("WITBE_PASSWORD")
WITBE_URL = os.getenv("WITBE_URL")

# === Variables pour une future API Centreon (si besoin) ===
CENTREON_LOGIN = os.getenv("CENTREON_LOGIN")
CENTREON_PASSWORD = os.getenv("CENTREON_PASSWORD")
CENTREON_URL = os.getenv("CENTREON_URL")

# === Délais de retry / heartbeat ===
DURATION_BETWEEN_HEARTBEAT = 25        # en secondes
DURATION_RETRY_TIMEOUT = 5 * 60        # 5 minutes
DURATION_BETWEEN_RETRY = 10            # en seconde

# === Configuration proxy (optionnelle) ===
USE_PROXY = os.getenv("USE_PROXY", "false").lower() == "true"

if USE_PROXY:
    os.environ["https_proxy"] = os.getenv("HTTPS_PROXY", "http://srv-proxy.intranet.opt:3128")
    os.environ["no_proxy"] = os.getenv("NO_PROXY", "localhost,localhost4,127.0.0.1,intranet.opt,dmz.opt")

