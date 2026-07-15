🧹 disabled_services_delete 7.pl — Suppression des services désactivés dans Centreon

📌 Description
Ce script Perl, créé par Loïc DINH le 22 août 2025, permet de supprimer automatiquement les services désactivés dans Centreon dont le dernier check est plus ancien qu’un certain nombre de jours (par défaut : 180 jours).
Avant toute suppression, le script effectue un dump complet de la base Centreon pour garantir une sauvegarde.

Il génère également :
- Un fichier CSV listant les services supprimés.
- Un fichier log détaillant les suppressions réussies ou échouées.

⚙️ Fonctionnement
1. Connexion à la base Centreon via les identifiants définis dans le script.
2. Requête SQL pour identifier les services :
   - Désactivés (service_activate = 0)
   - Enregistrés (service_register = 1)
   - Dont le last_check est plus vieux que X jours.
3. Dump de la base via mysqldump.
4. Tri des résultats par nom d’hôte et description du service.
5. Export CSV des services ciblés.
6. Suppression des services via requête SQL.
7. Log des actions dans un fichier dédié.

📁 Fichiers générés
- Dump SQL : /var/cache/centreon/backup/centreon-YYYYMMDD_HHMMSS.sql
- CSV : /usr/lib/centreon/plugins/optnc/audit-centreon/disabled_services_delete/YYYYMMDD_HHMMSS-disabled_services.csv
- Log : /var/log/centreon/audit/YYYYMMDD_HHMMSS-disabled_service_deleted.log

🧪 Utilisation
perl disabled_services_delete\ 7.pl

⚠️ Le script utilise des chemins et identifiants codés en dur. Vérifiez et modifiez si nécessaire :
- Identifiants MySQL ($db_user, $db_pass)
- Chemins de sortie ($output_dir, $log_dir, $dump_dir)
- Seuil de jours ($days_threshold)

✅ Prérequis
- Perl installé
- Accès à la base MySQL Centreon
- Droits suffisants pour exécuter mysqldump et supprimer des entrées dans la base
