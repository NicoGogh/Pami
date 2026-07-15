#!/usr/bin/env python3
"""
Plugin Witbe Test pour Centreon
Ce plugin permet de récupérer les résultats des tests Witbe et de les envoyer à Centreon
"""

import sys
import json
import time
import argparse
import requests
import threading
import logging
import urllib3
from typing import Dict, List, Optional, Any
from dataclasses import dataclass
from urllib.parse import urljoin

# Import des modules existants
from auth.witbe import get_witbe_token
from auth.centreon import get_centreon_token
from utils.centreon_status import CentreonStatus
from config import config

# Configuration du logging
logging.basicConfig(level=logging.INFO)

# Désactiver les warnings SSL
urllib3.disable_warnings(urllib3.exceptions.InsecureRequestWarning)


# Configuration des durées
DURATION_BETWEEN_HEARTBEAT = 25  # secondes
DURATION_RETRY_TIMEOUT = 300     # 5 minutes en secondes
DURATION_BETWEEN_RETRY = 10      # secondes

# Mapping des codes d'erreur Witbe vers Centreon
WITBE_ERROR_CODE_MAPPING = {
    10052: CentreonStatus.CRITICAL,
    10089: CentreonStatus.WARNING,
    55: CentreonStatus.UNKNOWN,
}


@dataclass
class TestResult:
    """Structure pour stocker les résultats d'un test"""
    host: str
    service: str
    status: int
    message: str
    metrics: List[str]


class WitbeAPI:
    """Client pour l'API Witbe"""
    
    def __init__(self):
        self.base_url = config.WITBE_URL
        self.session = requests.Session()
        self.headers = None
        self.heartbeat_thread = None
        self.stop_heartbeat = False
    
    def authenticate(self) -> bool:
        """Authentifie avec l'API Witbe"""
        print("[WITBE] Authentification...")
        self.headers = get_witbe_token()
        
        if not self.headers:
            print("CRITICAL: Échec de l'authentification Witbe")
            return False
        
        print("[WITBE] Authentification réussie")
        return True
    
    def heartbeat(self):
        """Maintient la session active"""
        # Pour le moment, désactiver le heartbeat qui semble poser problème
        # Vous pourrez le réactiver une fois que vous aurez identifié le bon endpoint
        print("[WITBE] Heartbeat désactivé temporairement")
        while not self.stop_heartbeat:
            time.sleep(DURATION_BETWEEN_HEARTBEAT)
            
        # Code original commenté pour référence:
        # while not self.stop_heartbeat:
        #     try:
        #         # Essayer différents endpoints de heartbeat possibles
        #         heartbeat_endpoints = [
        #             "/sessions/heartbeat",
        #             "/session/heartbeat", 
        #             "/heartbeat"
        #         ]
        #         
        #         success = False
        #         for endpoint in heartbeat_endpoints:
        #             url = f"{self.base_url}{endpoint}"
        #             response = self.session.post(url, headers=self.headers)
        #             if response.status_code == 200:
        #                 success = True
        #                 break
        #             elif response.status_code == 404:
        #                 continue  # Essayer l'endpoint suivant
        #         
        #         if not success:
        #             print(f"[WITBE] Warning: Heartbeat failed - aucun endpoint valide trouvé")
        #             
        #         time.sleep(DURATION_BETWEEN_HEARTBEAT)
        #     except Exception as e:
        #         print(f"[WITBE] Warning: Heartbeat error: {str(e)}")
        #         time.sleep(DURATION_BETWEEN_HEARTBEAT)
    
    def start_heartbeat(self):
        """Démarre le thread de heartbeat"""
        print("[WITBE] Démarrage du heartbeat...")
        self.stop_heartbeat = False
        self.heartbeat_thread = threading.Thread(target=self.heartbeat, daemon=True)
        self.heartbeat_thread.start()
    
    def stop_heartbeat_thread(self):
        """Arrête le thread de heartbeat"""
        if self.heartbeat_thread:
            print("[WITBE] Arrêt du heartbeat...")
            self.stop_heartbeat = True
            self.heartbeat_thread.join(timeout=5)
    
    def get_tasks(self) -> Optional[List[Dict]]:
        """Récupère les tasks Witbe"""
        try:
            print("[WITBE] Récupération des tasks...")
            url = f"{self.base_url}/tasks?summary=1"
            response = self.session.get(url, headers=self.headers, verify=False)
            
            if response.status_code == 401:
                print("CRITICAL: Vous n'êtes pas authorisé a consulté cette ressource (401 : Unauthorized)")
                return None
            elif response.status_code == 403:
                print("CRITICAL: Vous n'avez pas les droits pour consulter cette ressource (403 : Forbidden)")
                return None
            elif response.status_code != 200:
                print(f"CRITICAL: Witbe http errors : {response.text}")
                return None
            
            # Récupérer les tasks depuis le champ "tasks" de la réponse
            response_data = response.json()
            tasks = response_data.get("tasks", [])
            print(f"[WITBE] {len(tasks)} tasks récupérées")
            return tasks
            
        except Exception as e:
            print(f"CRITICAL: Une erreur est apparu pour la requete get_tasks ({str(e)})")
            return None
    
    def get_test_results(self, task_id: str, run_id: str) -> Optional[Dict]:
        """Récupère les résultats d'un test avec retry en cas de test non terminé"""
        start_time = time.time()
        attempt = 0
        
        while time.time() - start_time < DURATION_RETRY_TIMEOUT:
            attempt += 1
            try:
                # Adapter l'URL selon votre API - plusieurs formats possibles
                possible_urls = [
                    f"{self.base_url}/tasks/{task_id}/runs/{run_id}/results",
                    f"{self.base_url}/tasks/{task_id}/runs/{run_id}",
                    f"{self.base_url}/task/{task_id}/run/{run_id}",
                    f"{self.base_url}/tasks/{task_id}/results"
                ]
                
                for url in possible_urls:
                    response = self.session.get(url, headers=self.headers, verify=False)
                    
                    if response.status_code == 204:
                        # Test non terminé, on attend avant de réessayer
                        print(f"[WITBE] Test {task_id}/{run_id} non terminé (tentative {attempt}), retry dans {DURATION_BETWEEN_RETRY}s...")
                        time.sleep(DURATION_BETWEEN_RETRY)
                        break  # Sortir de la boucle des URLs pour réessayer
                    elif response.status_code == 200:
                        print(f"[WITBE] Résultats récupérés pour {task_id}/{run_id}")
                        return response.json()
                    elif response.status_code == 404:
                        continue  # Essayer l'URL suivante
                    elif response.status_code == 401:
                        print("CRITICAL: Vous n'êtes pas authorisé a consulté cette ressource (401 : Unauthorized)")
                        return None
                    elif response.status_code == 403:
                        print("CRITICAL: Vous n'avez pas les droits pour consulter cette ressource (403 : Forbidden)")
                        return None
                    else:
                        print(f"[WITBE] Erreur {response.status_code} pour URL {url}: {response.text}")
                        continue  # Essayer l'URL suivante
                
                # Si on arrive ici, c'était un 204 (test non terminé) ou toutes les URLs ont échoué
                if response.status_code != 204:
                    print(f"CRITICAL: Aucune URL valide trouvée pour récupérer les résultats")
                    return None
                    
            except Exception as e:
                print(f"CRITICAL: Une erreur est apparu pour la requete get_test_results ({str(e)})")
                return None
        
        # Timeout atteint
        print(f"[WITBE] Timeout atteint pour le test {task_id}/{run_id}")
        return {"timeout": True}
    
    def close_session(self):
        """Ferme la session Witbe"""
        try:
            self.stop_heartbeat_thread()
            
            # Essayer différents endpoints de fermeture de session
            close_endpoints = [
                "/sessions",
                "/session", 
                "/logout"
            ]
            
            success = False
            for endpoint in close_endpoints:
                url = f"{self.base_url}{endpoint}"
                response = self.session.delete(url, headers=self.headers)
                
                if response.status_code in [200, 204]:
                    print("[WITBE] Session fermée avec succès")
                    success = True
                    break
                elif response.status_code == 404:
                    continue  # Essayer l'endpoint suivant
            
            if not success:
                print("[WITBE] Warning: Aucun endpoint de fermeture de session valide trouvé")
                
        except Exception as e:
            print(f"[WITBE] Warning: Erreur lors de la fermeture de session: {str(e)}")


class CentreonAPI:
    """Client pour l'API Centreon"""
    
    def __init__(self):
        self.base_url = config.CENTREON_URL
        self.session = requests.Session()
        self.token = None
    
    def authenticate(self) -> bool:
        """Récupère le token d'authentification Centreon"""
        print("[CENTREON] Authentification...")
        self.token = get_centreon_token()
        
        if not self.token:
            print("CRITICAL: Échec de l'authentification Centreon")
            return False
        
        print("[CENTREON] Authentification réussie")
        return True
    
    def send_test_results(self, results: List[TestResult]) -> Dict[str, List[str]]:
        """Envoie les résultats de tests à Centreon"""
        print(f"[CENTREON] Envoi de {len(results)} résultats...")
        
        errors = {
            "service_not_found": [],
            "send_errors": []
        }
        
        headers = {
            "Authorization": f"Bearer {self.token}",
            "Content-Type": "application/json"
        }
        
        for result in results:
            try:
                # Préparer les données pour Centreon
                data = {
                    "host": result.host,
                    "service": result.service,
                    "status": result.status,
                    "output": result.message
                }
                
                # Ajouter les métriques si présentes
                if result.metrics:
                    data["perfdata"] = "|".join(result.metrics)
                
                # Endpoint pour soumettre les résultats (à adapter selon votre API Centreon)
                url = f"{self.base_url}/monitoring/services/submitresult"
                response = self.session.post(url, json=data, headers=headers)
                
                if response.status_code == 404:
                    errors["service_not_found"].append(f"host : {result.host}, service : {result.service}")
                elif response.status_code == 401:
                    print("CRITICAL: Vous n'êtes pas authorisé a consulté cette ressource (401 : Unauthorized)")
                    errors["send_errors"].append(f"host : {result.host}, service : {result.service}")
                elif response.status_code == 403:
                    print("CRITICAL: Vous n'avez pas les droits pour consulter cette ressource (403 : Forbidden)")
                    errors["send_errors"].append(f"host : {result.host}, service : {result.service}")
                elif response.status_code not in [200, 201]:
                    print(f"[CENTREON] Erreur envoi {result.host}/{result.service}: {response.status_code} - {response.text}")
                    errors["send_errors"].append(f"host : {result.host}, service : {result.service}")
                else:
                    print(f"[CENTREON] Résultat envoyé: {result.host}/{result.service} - Status: {result.status}")
                    
            except Exception as e:
                print(f"[CENTREON] Erreur envoi {result.host}/{result.service}: {str(e)}")
                errors["send_errors"].append(f"host : {result.host}, service : {result.service}")
        
        return errors


class WitbeTestPlugin:
    """Plugin principal pour les tests Witbe"""
    
    def __init__(self):
        self.witbe_api = WitbeAPI()
        self.centreon_api = CentreonAPI()
        self.avoid_metrics = []
        self.no_metrics = False
    
    def parse_arguments(self):
        """Parse les arguments de la ligne de commande"""
        parser = argparse.ArgumentParser(description="Plugin Witbe Test pour Centreon")
        parser.add_argument("--avoid-metrics", type=str, help="Métriques à éviter (séparées par des virgules)")
        parser.add_argument("--no-metrics", action="store_true", help="Ne pas récupérer les métriques")
        
        args = parser.parse_args()
        
        if args.avoid_metrics:
            self.avoid_metrics = [metric.strip() for metric in args.avoid_metrics.split(",")]
            print(f"[CONFIG] Métriques à éviter: {self.avoid_metrics}")
        
        self.no_metrics = args.no_metrics
        if self.no_metrics:
            print("[CONFIG] Mode sans métriques activé")
    
    def filter_centreon_tasks(self, tasks: List[Dict]) -> List[Dict]:
        """Filtre les tasks pour ne garder que celles concernant Centreon"""
        centreon_tasks = []
        
        # Pour débugger, affichons la structure d'une task
        if tasks and len(tasks) > 0:
            print(f"[DEBUG] Structure de la première task: {json.dumps(tasks[0], indent=2)}")
        
        for task in tasks:
            # Vérifier que task est bien un dictionnaire
            if not isinstance(task, dict):
                print(f"[PLUGIN] Warning: Task ignorée (type invalide): {type(task)}")
                continue
                
            # Afficher les champs disponibles pour comprendre la structure
            print(f"[DEBUG] Champs de la task: {list(task.keys())}")
                
            # Logique de filtrage à adapter selon vos critères
            # Exemples de critères possibles:
            task_name = task.get("name", "").lower() if isinstance(task.get("name"), str) else ""
            task_tags = task.get("tags", []) if isinstance(task.get("tags"), list) else []
            
            # Pour le moment, accepter TOUTES les tasks pour tester
            # Vous pourrez affiner le filtrage plus tard
            centreon_tasks.append(task)
            print(f"[DEBUG] Task ajoutée: {task.get('name', 'unnamed')} (ID: {task.get('id', 'no-id')})")
            
            # Critères de filtrage (désactivés pour le debug)
            # # Critère 1: Nom contient "centreon"
            if "centreon" in task_name:
                centreon_tasks.append(task)
                continue
            # 
            # # Critère 2: Tag "centreon" présent
            if task_tags and any(
               isinstance(tag, dict) and 
               isinstance(tag.get("name"), str) and 
               tag.get("name", "").lower() == "centreon" 
               for tag in task_tags
            ):
               centreon_tasks.append(task)
               continue
            # 
            # # Critère 3: Champ spécifique centreon_enabled
            if task.get("centreon_enabled", False):
               centreon_tasks.append(task)
               continue
        
        print(f"[PLUGIN] {len(centreon_tasks)} tasks Centreon trouvées sur {len(tasks)} tasks totales")
        return centreon_tasks
    
    def extract_kpis(self, step_data: Dict, step_name: str, step_index: int) -> List[str]:
        """Extrait les KPIs d'un step de test"""
        if self.no_metrics:
            return []
        
        kpis = []
        step_kpis = step_data.get("kpis", {})
        
        for kpi_name, kpi_value in step_kpis.items():
            if kpi_name in self.avoid_metrics:
                continue
            
            # Ne prendre que les valeurs numériques et booléennes
            if isinstance(kpi_value, (int, float)):
                kpi_str = f"{step_index}-{step_name}#{kpi_name}={kpi_value}"
                kpis.append(kpi_str)
            elif isinstance(kpi_value, bool):
                value = 1 if kpi_value else 0
                kpi_str = f"{step_index}-{step_name}#{kpi_name}={value}"
                kpis.append(kpi_str)
        
        return kpis
    
    def determine_status(self, test_data: Dict) -> int:
        """Détermine le statut d'un test basé sur serviceAvailability et sanityCheck"""
        service_availability = test_data.get("serviceAvailability", True)
        sanity_check = test_data.get("sanityCheck", True)
        
        if not service_availability or not sanity_check:
            status_code = test_data.get("statusCode", CentreonStatus.UNKNOWN)
            
            # Utiliser le mapping si le code est connu
            if status_code in WITBE_ERROR_CODE_MAPPING:
                return WITBE_ERROR_CODE_MAPPING[status_code]
            elif CentreonStatus.is_valid(status_code):
                return status_code
            else:
                return CentreonStatus.UNKNOWN
        
        return CentreonStatus.OK
    
    def process_test_results(self, task: Dict, test_data: Dict) -> TestResult:
        """Traite les résultats d'un test"""
        # Extraire host et service depuis la task
        # À adapter selon la structure réelle de vos tasks
        host = task.get("host", task.get("hostname", "unknown_host"))
        service = task.get("service", task.get("name", "unknown_service"))
        
        status = self.determine_status(test_data)
        
        # Construire le message
        message_parts = []
        if not test_data.get("serviceAvailability", True):
            message_parts.append("Service non disponible")
        if not test_data.get("sanityCheck", True):
            message_parts.append("Contrôle de sanité échoué")
        
        # Ajouter des informations supplémentaires du test si disponibles
        if test_data.get("errorMessage"):
            message_parts.append(test_data["errorMessage"])
        
        message = "; ".join(message_parts) if message_parts else "Test OK"
        
        # Extraire les KPIs
        metrics = []
        if not self.no_metrics:
            steps = test_data.get("steps", [])
            for i, step in enumerate(steps, 1):
                step_name = step.get("name") or step.get("label", f"step{i}")
                step_kpis = self.extract_kpis(step, step_name, i)
                metrics.extend(step_kpis)
            
            # KPIs globaux du test
            global_kpis = self.extract_kpis(test_data, "global", 0)
            metrics.extend(global_kpis)
        
        return TestResult(host, service, status, message, metrics)
    
    def run(self) -> int:
        """Exécute le plugin"""
        print("[PLUGIN] Démarrage du plugin Witbe Test")
        
        # 1. Parse des arguments
        self.parse_arguments()
        
        # 2. Vérification de la configuration
        required_config = [
            config.WITBE_EMAIL, config.WITBE_PASSWORD, config.WITBE_URL,
            config.CENTREON_LOGIN, config.CENTREON_PASSWORD, config.CENTREON_URL
        ]
        
        if any(not var for var in required_config):
            print("CRITICAL: Configuration incomplète - veuillez vérifier le fichier .env")
            return CentreonStatus.CRITICAL.value.value
        
        try:
            # 3. Authentification Witbe
            if not self.witbe_api.authenticate():
                return CentreonStatus.CRITICAL.value
            
            # 4. Démarrage du heartbeat
            self.witbe_api.start_heartbeat()
            
            # 5. Authentification Centreon
            if not self.centreon_api.authenticate():
                return CentreonStatus.CRITICAL.value
            
            # 6. Récupération des tasks Witbe
            tasks = self.witbe_api.get_tasks()
            if tasks is None:
                return CentreonStatus.CRITICAL.value
            
            # 7. Filtrage des tasks Centreon
            centreon_tasks = self.filter_centreon_tasks(tasks)
            
            # Pour le debug, ne pas s'arrêter si aucune task Centreon n'est trouvée
            # if not centreon_tasks:
            #     print("WARNING: Aucune task Centreon trouvée")
            #     return CentreonStatus.WARNING
            
            # 8. Traitement des tests
            results = []
            unfinished_tests = []
            undefined_codes = set()
            
            for task in centreon_tasks:
                # Vérifier que task est bien un dictionnaire
                if not isinstance(task, dict):
                    print(f"[PLUGIN] Task ignorée (type invalide): {type(task)}")
                    continue
                    
                task_id = task.get("id")
                # Le run_id peut être dans différents champs selon l'API
                run_id = task.get("run_id") or task.get("lastRunId") or task.get("current_run_id")
                
                if not task_id or not run_id:
                    task_name = task.get("name", "unknown") if isinstance(task.get("name"), str) else "unknown"
                    print(f"[PLUGIN] Task {task_name} ignorée: ID ou RunID manquant")
                    continue
                
                task_name = task.get("name", task_id) if isinstance(task.get("name"), str) else str(task_id)
                print(f"[PLUGIN] Traitement task {task_name}")
                test_data = self.witbe_api.get_test_results(task_id, run_id)
                
                if test_data is None:
                    continue
                elif isinstance(test_data, dict) and test_data.get("timeout"):
                    host = task.get("host", task.get("hostname", "unknown_host"))
                    service = task.get("service", task.get("name", "unknown_service"))
                    # S'assurer que host et service sont des strings
                    host = str(host) if host is not None else "unknown_host"
                    service = str(service) if service is not None else "unknown_service"
                    unfinished_tests.append(f"host : {host}, service : {service}")
                else:
                    # Vérifier que test_data est un dictionnaire
                    if not isinstance(test_data, dict):
                        print(f"[PLUGIN] Données de test invalides pour {task_name}: {type(test_data)}")
                        continue
                        
                    # Vérifier les codes non définis
                    status_code = test_data.get("statusCode")
                    if (status_code is not None and 
                        not CentreonStatus.is_valid(status_code) and 
                        status_code not in WITBE_ERROR_CODE_MAPPING):
                        undefined_codes.add(status_code)
                    
                    result = self.process_test_results(task, test_data)
                    results.append(result)
            
            # 9. Envoi des résultats à Centreon
            if results:
                centreon_errors = self.centreon_api.send_test_results(results)
            else:
                centreon_errors = {"service_not_found": [], "send_errors": []}
            
            # 10. Fermeture de la session Witbe
            self.witbe_api.close_session()
            
            # 11. Génération du message de sortie
            total_tasks = len(tasks)
            centreon_task_count = len(centreon_tasks)
            
            warning_messages = []
            
            if centreon_errors["service_not_found"]:
                warning_messages.append("Service introuvable " + ", ".join(centreon_errors["service_not_found"]))
            
            if unfinished_tests:
                warning_messages.append("Test non fini " + ", ".join(unfinished_tests))
            
            if undefined_codes:
                codes_str = ", ".join(map(str, undefined_codes))
                warning_messages.append(f"Code non défini {codes_str}")
            
            if warning_messages:
                print(f"WARNING: {', '.join(warning_messages)}")
                return CentreonStatus.WARNING.value
            else:
                print(f"OK: Nombre de task : {total_tasks}, Nombre de task centreon : {centreon_task_count}")
                return CentreonStatus.OK.value
        
        except Exception as e:
            print(f"CRITICAL: Erreur inattendue: {str(e)}")
            return CentreonStatus.CRITICAL.value
        
        finally:
            # S'assurer que la session Witbe est fermée
            if hasattr(self, 'witbe_api') and self.witbe_api:
                self.witbe_api.close_session()


def main():
    """Point d'entrée principal"""
    plugin = WitbeTestPlugin()
    exit_code = plugin.run()
    sys.exit(exit_code)

if __name__ == "__main__":
    main()
