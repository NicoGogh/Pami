# Witbe plugins

## Introduction

Ce répertoire contient des plugins interagissant avec l'API de WITBE. La liste des plugins est la suivante:

- Plugin pour la remonté de l'état de santé des robots (robot-health)
- Plugin pour la remonté de l'état de santé des devices (device-health)
- Plugin pour la remonté des tests Witbe dans Centreon (witbe-test)

## Prérequis

Avoir golang d'installer sur ça machine.

## Installation 

Go est un langage de programmation qui compile directement le code source en un binaire exécutable. Contrairement aux langages interprétés, les programmes Go sont compilés en fichiers binaires natifs pour l'OS cible. Cela signifie que le résultat de la compilation est un fichier unique qui peut être exécuté sans dépendances externes supplémentaires.

Pour que le script Go fonctionne sur votre machine, vous devrez suivre quelques étapes afin de le compiler et d'avoir un environnement qui permette son exécution. Voici comment procéder :

1. Installer Go

Avant toute chose, installez Go sur votre machine en suivant les instructions officielles : https://golang.org/doc/install

2. Configurer GOPATH et GOBIN

Go utilise des variables d'environnement pour organiser ses fichiers.

GOPATH: Il s'agit du répertoire de travail de Go où se trouvent les fichiers sources, les dépendances, et les fichiers compilés.
Par défaut GOPATH sera : 
- Pour linux : $HOME/go
- Pour Window : %USERPROFILE%\go

GOBIN: Cette variable indique l'endroit où seront placés les fichiers binaires après la compilation. Par défaut, il est souvent défini à $GOPATH/bin. Vous pouvez également le personnaliser pour spécifier l'emplacement souhaité.

3. Ajouter le chemin vers les binaires GO a votre PATH (Non obligatoire avec Centreon)

Afin que les programmes golang puissent être éxécutés il faut ajouter le chemin des binaires a votre path. Par exemple sur linux vous pouvez ajouter a votre .bashrc la ligne suivante :

`export PATH=$PATH:MY_PATH_TO_GO_BIN`

4. Installer le script

Après avoir cloné le projet Go, vous pouvez installer le script sur votre machine avec :

`go install path/to/scriptDirectory`

Dans ce répertoire les scripts sont situés dans le dossier "cmd". Un exemple pour l'installation du plugin device-health serait le suivant :

`go install path/to/witbePlugins/cmd/device-health` ou si vous vous situez déjà dans le dossier device-health `go install .`

Une fois l'installation finit le fichier exécutable ce trouvera dans le dossier contenant les binaires go (comme explicité ci-dessus). Si le path a bien été ajouté vous pourez alors directement éxécuter le programme `device-health` dans le terminal.

Il est également possible d'installer tout les plugins d'un seul coup avec une seul commande, par exemple si vous vous trouvez a la racine du dossier Witbe-plugin vous pouvez taper :

`go install ./cmd/...`

5. Configuration pour Centreon

Centreon utilise un dossier spécifique pour stocker les plugins. Afin que l'installation d'un script (avec `go install`) place le binaire directement dans ce dossier vous pouvez modifier la variable GOBIN pour qu'elle pointe directement vers ce dossier. Go dispose d'une commande pour cela :

`go env -w GOBIN=/path/to/centreon/plugin/folder`

Il est important de ce rapeller que chaque modification du code source (config ou autre) doit donné lieux a un `go install` afin de modifier les binaires correspondant. 

## Configuration commune aux plugins 

Les plugins présents dans ce répertoire partage les mêmes fichier de configuration. Trois sont déja configuré, le troisième doit être configurer par l'utilisateur car il contient des informations sensibles. Les fichiers de configurations sont présents dans le dossier `/config`

### Fichier de configuration des durées utilisées

Ce fichier nommé `delay.go` permet de configurer certaines variables utilisées pour la gestion de durées : 

```go
package config

import "time"

const (
	DURATION_BETWEEN_HEARTBEAT = 25 * time.Second
	DURATION_RETRY_TIMEOUT     = 5 * time.Minute
	DURATION_BETWEEN_RETRY     = 10 * time.Second
)
```
- `DURATION_BETWEEN_HEARTBEAT` permet de définir la durée entre chaque appelle Heartbeat. Ces appelles permettent de maintenir la connexion avec Witbe le temp du traitement du script.
- `DURATION_RETRY_TIMEOUT` permet de définir la durée d'attente maximum pour la récupération des tests witbe  
- `DURATION_BETWEEN_RETRY` permet de définir la durée entre deux tentatives de récupération des tests Witbe

### Fichier de configuration du proxy

```go
package config

import "os"

func SetupProxyEnv() {
	os.Setenv("https_proxy", "http://srv-proxy.intranet.opt:3128")
	os.Setenv("no_proxy", "localhost,localhost4,127.0.0.1,intranet.opt,dmz.opt")
}
```

### Fichier de configuration du mapping des codes d'erreur

```go
package config

type ErrorCodeMapping map[int]int

// map witbe error code to centreon error code
var WitbeErrorCodeMapping ErrorCodeMapping = ErrorCodeMapping{
	10052: 2,
	10089: 1,
	55: 3,
}
```

Ce fichier permet de définir le mapping pour les codes d'erreurs. Dans le cas ci-dessus si witbe renvoi un code d'erreur 10052, le plugin le remplacera par un code 2 (CRITICAL) etc...

### Fichier de configuration des variables d'API

Ce fichier devra être complété par l'utilisateur, si ce n'est pas le cas des erreurs de type `request error` apparaîtront  

```go
package config

const (
	WITBE_EMAIL    = "MY_WITBE_EMAIL"
	WITBE_PASSWORD = "MY_WITBE_PASSWORD"
	WITBE_URL      = "WITBE_URL"

	CENTREON_LOGIN    = "MY_CENTREON_LOGIN"
	CENTREON_PASSWORD = "MY_CENTREON_PASSWORD"
	CENTREON_URL      = "CENTREON_URL"
)
```

- `WITBE_EMAIL` l'email utilisé pour la connexion a Witbe
- `WITBE_PASSWORD` le mot de passe utilisé pour la connexion Witbe
- `WITBE_URL` l'url du server witbe, doit contenir le numéro de version de l'API sans "/" a la fin ex : https://witbeHost.test/api/v1

- `CENTREON_LOGIN` l'identifiant utilisé pour la connexion a Centreon
- `CENTREON_PASSWORD` le mot de passe utilisé pour la connexion à Centreon
- `CENTREON_URL` l'url du server Centreon, doit contenir le numéro de version de l'API sans "/" a la fin ex : https://centreonHost.test/centreon/api/v24.04

## Gestion des erreurs

Les trois plugins ont globalement les mêmes erreurs que vous pouvez retrouvez ci-dessous

| Cas d'erreur                                                        | Message d'erreur                                                        |
|---------------------------------------------------------------------|-------------------------------------------------------------------------|
| Variable du fichier config/env non redéfinit par l'utilisateur      | Une erreur est apparu pour la requete {requeteName} ({errorMessage})    |
| Requête Http impossible (connexion, mauvais format de requête etc.) | Une erreur est apparu pour la requete {requeteName} ({errorMessage})    |
| Erreur lors de la récupération du body de la réponse Http           | Impossible de récupérer le corp de la requête : {bodyType} ({errorMessage})|
| Erreur lors de la désérialisation de la réponse http                | Impossible de désérialisé la réponse {responseType} ({errorMessage})    |
| Erreur de conversion Json                                           | Impossible de convertir en json {datatype} ({errorMessage})             |
| Réponse Witbe avec un code Http différent de 2XX                    | Witbe http errors : {errorDetails}                                      |
| Réponse Centreon avec un code Http différent de 2XX                 | Centreon http errors : {errorDetails}                                   |
| Réponse avec status code 403                                        | {requestName} : Vous n'avez pas les droits pour consulter cette ressource (403 : Forbidden) |
| Réponse avec status code 401                                        | {requestName} : Vous n'êtes pas authorisé a consulté cette ressource (401 : Unauthorized) |

## Plugin robot-health

### Introduction

Ce plugin permet de remonter l'état de santé des robots Witbe.

### Détails du plugin

le plugin effectue les étapes suivantes :

1. Setup du proxy
2. Création d'un nouvelle session Witbe avec récupération du token générer
3. Récupération des robots Witbe à l'aide du token récupérer
4. Traitement des robots retournés par l'API pour en extraire les informations pertinantes pour le besoin du plugin (statut, message)
5. Affichage des informations traités dans le format de sortie des plugins Centreon 
6. Fermeture de la session Witbe à l'aide du token générer lor de la création de la session
7. Fin du script avec un code corespondant au status généré par le plugin (0,1,2)

### Exemples de sorties du plugin robot-health

1. Exemple pour un status OK

```
OK: Tout les robots sont OK
```

2. Exemple pour un status WARNING

```
WARNING: test warning 1(software=Not up to date), test warning 2(software=Not valid)
```

3. Exemple pour un status CRITICAL

```
CRITICAL: test critical 1(connection=Not Available,operationalStatus=Not Active), test critical 2(license=Invalid license,software=Not valid)
```

4. Exemple si aucun robot

```
 CRITICAL: Aucun robots Witbe
```

5. Exemple avec status CRITICAL et WARNING

```
CRITICAL: test critical 1(connection=Not Available,operationalStatus=Not Active), test critical 2(license=Invalid license,software=Not valid), test warning 1(software=Not up to date), test warning 2(software=Not valid)
```

### Règles de gestion utilisées

Le plugin renvoi un critial dans les cas suivants : 

- Si le status "connection" est différent de "Available"
- Si le status "license" est différent de "Valid license"
- Si le status "operational_status" est différent de "Active"

Le plugin renvoi un warning dans le cas suivant :

- Si le status "software" est différent de "Up to date"

## Plugin device-health

### Introduction

Ce plugin permet de remonter l'état de santé des devices Witbe.

### Détails du plugin

Le plugin effectue les étapes suivantes :

1. Setup du proxy
2. Création d'un nouvelle session Witbe avec récupération du token générer
3. Récupération des devices Witbe à l'aide du token récupérer
4. Traitement des devices retournés par l'API pour en extraire les informations pertinantes pour le besoin du plugin (statut, message)
5. Affichage des informations traités dans le format de sortie des plugins Centreon 
6. Fermeture de la session Witbe à l'aide du token générer lor de la création de la session
7. Fin du script avec un code corespondant au status généré par le plugin (0,1,2)

### Exemples de sorties du plugin device-health

1. Exemple pour un status OK

```
OK: Tout les devices sont OK
```

2. Exemple pour un status WARNING

```
WARNING: test warning 1(Locked=true), test warning 2(Locked=true)
```

3. Exemple pour un status CRITICAL

```
CRITICAL: test critical 1(operationalStatus=Not Active), test critical 2(operationalStatus=Inactive,Locked=true)
```

4. Exemple si aucun device

```
CRITICAL: Aucun device Witbe
```

5. Exemple status CRITICAL et WARNING

```
CRITICAL: test critical 1(operationalStatus=Not Active), test critical 2(operationalStatus=Inactive,Locked=true), test warning 1(Locked=true), test warning 2(Locked=true)
```

### Règle de gestion utilisée

Le plugin renvoi un critical pour le cas suivant :

- Si le status "operational_status" est différent de "Active"

Le plugin renvoi un warning pour le cas suivant :

- Si le champ "locked" est a "true"

## Plugin Witbe-test

### Introduction 

Ce plugin permet de faire la remonté des résultats de tests executé sur Witbe pour des services Centreon. Les services Centreon sont mit à jours via sont API. 

### Détail du plugin

Le plugin effectue les étapes suivantes :

1. Setup du proxy
2. Récupération des flags si présents dans la commande 
3. Création d'une session Witbe avec récupération du token généré 
4. Lancement d'un thread chargé de maintenir la session ouverte via le heartbeat le temps de l'execution du script
5. Récupération du Token Centreon
6. Récupération des Tasks (ou scénarios) Witbe
7. Filtre les tasks pour ne garder que celles qui concerne Centreon 
8. Pour chaque tasks Centreon on récupère le RunId puis les résultats des tests Witbe. Si les tests ne sont pas terminé (code 204) ont tente la récupération en boucle jusqu'a atteindre le timeout définit dans la config
9. Convertion des résultats obtenue en objet pret a être envoyé via l'API de Centreon
10. Envoi des données a Centreon
11. Arret du thread chargé de maintenir la session Witbe active
12. Fermeture de la session Witbe
13. Affichage du statut avec le code de sorti correspondant

### Fonctionnement pour la récupération des résulats des tests

- Fonctionnement pour la récupération des status :

Le status d'un test witbe sur un service Centreon est définis par les kpis "serviceAvailability" et "sanityCheck". Si au moins un est égale à "false" on récupere le status code correspondant, si le status code est un code connu (0,1,2,3) on utilise ce code, sinon le mapping de la config ou on utilise le code 3 (UNKNOW)

- Fonctionnement pour la récupération des KPIs

Le plugin remonte tout les kpis qui on une valeur de type nombre ou boolean (true = 1, false = 0) et ignore les autres

un kpis a le format suivant : `1-reportKPI#stepAvailability=1` 

la partie avant le "#" correspond a l'identifiant de l'étape du test. Celui-ci est définit par le champ "Name" ou "Label", si aucun de ces champs n'est définit on retourne "unknow"

La partie après le "#" correspond a l'identifiant du Kpi avec sa valeur

il peut arriver des cas ou un test a des identifiants d'étape et de kpi similaire, dans ce cas on place un index en début de l'identifiant d'étape


### Retour possible du plugin

Si toute les opérations se sont bien passé le plugin retourne un status code OK avec le nombre de task total traité et parmi ces task le nombre concernant Centreon :

```
OK: Nombre de task : 60, Nombre de task centreon : 2
```

Si une ou des opérations se sont mal passé les retours peuvent être les suivants :

- Cas ou des services sont introuvables (hôte Centreon trouvé mais service corespondant introuvable sur Centreon), le message indique pour chaque service introuvable le nom de l'hôte et du service

```
WARNING: Service introuvable host : host1, service : service1, host : host2, service : service2
```

- Cas ou des résultats de tests n'ont pas pu être récupéré (passé un certains delai le plugin ne tente plus de récupérer les tests toujours en cours), le message indique le nom de l'hôte et du service

```
WARNING: Test non fini host : hostName1, service : serviceName1
```

- Cas ou un des code de retour n'est pas un code centreon et que le code n'est pas défini dans le mapping de la config 

```
WARNING: Code non défini 1056, 588
```

- Cas service introuvable, tests non fini et code non défini, le message affiche la combinaison des deux messages ci-dessus:

```
WARNING: Service introuvable host : host1, service : service1, host : host2, service : service2, Test non fini host : hostName1, service : serviceName1, host : hostName2, service : serviceName2, Code non défini 10052, -58
```

### Options du plugin

Le plugin peut être executé avec deux options :

- Option "avoid-metrics", cela permet d'indiquer au plugin les metrics a ne pas récupérer, chaque metrics doit être séparé par une virgule : 

```
witbe-test --avoid-metrics=metric1,metric2,metric3
```

- Option "no-metrics", cela permet d'indiquer au plugin de ne pas récupérer les metrics :

```
witbe-test --no-metrics
```
