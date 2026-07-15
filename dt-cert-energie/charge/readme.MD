###############################################################################
#   NOM DU SCRIPT : charge_mensuelle_central.sh
#   DESCRIPTION   : Extraction RRD & Agrégation des charges (Ampères)
#   PROJET        : Suivi Énergie Centreon
#
#   👤 AUTEUR     : Loïc DINH
#   🛠 RÔLE       : Centreon Administrator / Integrator
#   📅 CRÉATION   : 18 Mars 2026
###############################################################################

# 📊 Documentation : Automatisation des Rapports de Charge Mensuelle (Centreon)

Ce script fusionne l'extraction de données de performance RRD et l'agrégation d'intensité pour générer des rapports de consommation électrique (Ampères) pour les infrastructures centrales.

---

## 📂 Fichiers du Projet

### 📥 Entrées (Sources)
Ces fichiers doivent obligatoirement se trouver dans le même répertoire que le script (le script se déplace automatiquement dans son propre dossier au lancement):
* **`redresseur_charge_metric_id.csv`** : Liste des équipements à monitorer (ID Centreon, Hostname, Service).
* **`Charge_Moyenne_Central_template.csv`** : Modèle définissant la structure du rapport final et les associations de colonnes H1/H2.

### 📤 Sorties (Rapports Générés)
Conformément à la standardisation de tes scripts d'exploitation, les fichiers sont générés dans le dossier : **`/var/spool/centreon`**.
Le script génère deux fichiers horodatés basés sur le **mois précédent** :
* **`rapport_charge_YYYY_MM.csv`** : Données brutes extraites de Centreon (Max et Moyenne).
* **`Charge_Moyenne_Central_YYYY_MM.csv`** : Rapport final consolidé. Il inclut désormais les moyennes individuelles de chaque hôte (`CHARGE_MOYENNE_HOST1`, `CHARGE_MOYENNE_HOST2`) ainsi que la somme totale calculée (`CHARGE MOYENNE`).

---

## ⚙️ Logique de Fonctionnement

### 1. Configuration et Localisation
Le script force son exécution dans son propre répertoire (`cd "$(dirname "$0")"`) pour garantir l'accès aux sources, tout en définissant un `PATH` standard pour une fiabilité totale sous `cron`.

### 2. Calcul Temporel Automatique
Le script détermine dynamiquement la période de reporting (du 1er au dernier jour du mois précédent).

### 3. Étape 1 : Extraction RRD (Méthode `rrdtool`)
Pour chaque métrique listée, le script interroge les fichiers dans `/var/lib/centreon/metrics/` pour extraire la **Moyenne** et le **Maximum**.

### 4. Étape 2 : Agrégation et Calcul
Le script utilise le template pour identifier les colonnes sources. Pour chaque ligne, il effectue désormais deux actions :
* Récupération et insertion des moyennes individuelles pour chaque hôte : `Moyenne(H1)` et `Moyenne(H2)`.
* Calcul et insertion du total : `TOTAL_MOYENNE = Moyenne(H1) + Moyenne(H2)`.

Le fichier final généré comporte ainsi 9 colonnes (au lieu de 7) pour détailler la charge de chaque équipement avant d'afficher le total du site.

---

## 🚀 Utilisation

### Exécution
Lancez le script avec l'utilisateur `centreon` :
```bash
sh /usr/lib/centreon/plugins/optnc/dt-cert-energie/charge/charge_mensuelle_central.sh
