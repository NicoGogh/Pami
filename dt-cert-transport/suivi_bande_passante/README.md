# 📊 rrd_max_average.sh - Extracteur de Statistiques Centreon

## 📝 Informations Générales
* **Auteur :** Loïc DINH
* **Date de mise à jour :** Avril 2026
* **Version :** 2.0 (Prise en charge de la période et des colonnes dynamiques)
* **Description :** Ce script d'administration automatise l'extraction des métriques de performance (Maximum et Moyenne) depuis les bases RRD de Centreon, en se basant sur une liste d'équipements et de services fournie via des fichiers CSV. Conçu pour s'intégrer de manière fluide dans les tâches d'exploitation régulières, il gère intelligemment la variabilité des colonnes de contexte.

---

## ✨ Nouveautés de cette version
* **Support des périodes personnalisées :** Ajout de l'option `-p AA_MM` pour forcer l'extraction sur un mois précis, sans être limité au mois précédent.
* **Gestion dynamique des colonnes additionnelles :** Conservation intelligente des colonnes supplémentaires (ex: client, zone, type de réseau) issues des fichiers sources.
* **Prise en charge de la vitesse de lien (`link_speed`) :** Intégration en 4ème position pour une meilleure lisibilité et un formatage homogène.
* **Support des alias MySQL :** Optimisation des appels à la base de données `centreon_storage` via `mysqldbrep`.

---

## 🛠 Prérequis et Configuration
* **Système :** Serveur Centreon (Central ou Poller) disposant d'un accès en lecture aux fichiers RRD.
* **Dépendances :** * `rrdtool`
  * Outils systèmes standards : `awk`, `cut`, `date`
  * Un accès MySQL configuré via le groupe `dbrep` (fichier `~/.my.cnf` conseillé).
* **Arborescence par défaut :**
  * Dossier d'entrée : `/usr/lib/centreon/plugins/optnc/dt-cert-transport/suivi_bande_passante`
  * Fichiers RRD (`METRICS_DIR`) : `/var/lib/centreon/metrics`
* **Permissions :** Le script doit avoir les droits d'exécution (`chmod +x rrd_max_average.sh`).

---

## 📁 Structure des Fichiers d'Entrée (CSV)

Le script prend en entrée des fichiers CSV délimités par des points-virgules (`;`). 
Il s'adapte automatiquement à vos différents exports, à condition de respecter l'ordre strict des **4 premières colonnes** :

1. `host_name` : Nom de l'hôte dans Centreon.
2. `service_description` : Nom exact du service.
3. `metric_name` : Nom de la métrique ciblée (ex: `traffic_out`).
4. `link_speed` : Capacité de la ligne (ex: `1,00E+10`, `1000000000`).

**💡 Colonnes facultatives (Métadonnées) :**
Toute colonne ajoutée à partir de la 5ème position sera lue, conservée et nommée `col5`, `col6`, etc. dans l'en-tête du fichier de sortie.

### Exemples de formats pris en charge :
* **Format standard (4 colonnes)** - *Ex: `bp_ntw_sas.csv`*
  ```csv
  SAS-PK5-01;Traffic-AD-lag-33-NTW-SAS-PK5-01-SAS-LKO-01;traffic_out;2,00E+10
