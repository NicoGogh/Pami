# Script de Découverte SNMP pour PDU Aten

Ce script Perl effectue une découverte SNMP sur des PDUs (Power Distribution Units) Aten et affiche les résultats au format XML. Il utilise SNMP pour interroger l'Id, le statut ainsi que le noms des prises pour un hote donné.

## Prérequis

- Perl 5  

Modules Perl requis :
- Getopt::Long
- XML::LibXML
- Net::SNMP

## Installation

Vous pouvez installer les modules requis en utilisant CPAN ou votre installateur de modules Perl préféré.

Exemple d'installation utilisant cpanm :

```shell
cpanm Getopt::Long XML::LibXML Net::SNMP
```

## Utilisation

Ouvrir un terminal dans le dossier et effectué la commande ci-dessous :
perl main.pl --hostname <hostname> --snmp-version <snmp_version> --snmp-community <snmp_community> [--disco-format] [--disco-show]

Voici le detail des paramètres utilisé :

 - `--hostname` : adresse IP de l'agent SNMP cible
 - `--snmp-version` : La version SNMP à utiliser (1, 2c, 3)
 - `--snmp-community` : La chaine de communauté SNMP pour l'authentification
 - `--disco-format` : Si fournit, le script affiche le format de découverte en XML
 - `--disco-show` : Si fournit, le script effectue la découverte SNMP et affiche le résulats au format XML

## Exemple de sortie 

Avec utilisation de --discot-format : 

```xml
<?xml version="1.0" encoding="utf-8"?>
<data>
  <element>id</element>
  <element>status</element>
  <element>name</element>
</data>
```

Avec utilisation de --disco-show : 

```xml
<?xml version="1.0" encoding="utf-8"?>
<data>
   <label id="1" status="2" name="ROUTEUR PSM 1"/>
   <label id="2" status="2" name="ROUTEUR PSM 2"/>
   <label id="3" status="2" name="ROUT CISCO RRASR9001"/>
   <label id="4" status="2" name="ROUTEUR PSM 4"/>
   <label id="5" status="1" name=""/>
   <label id="6" status="1" name=""/>
   <label id="7" status="1" name=""/>
   <label id="8" status="1" name=""/>
</data>

```
## Détails du script 

Le script effectue les étapes suivante :

1. Analyse les arguments de la ligne de commande à l'aide de `Getopt::Long`.
2. Initialise un document XML à l'aide de `XML::LibXML`.
3. Si `--disco-format` est spécifié, il affiche le format de découverte en XML.
4. Si `--disco-show` est spécifié il effectue les étapes suivantes : 
   - Établit une session SNMP avec le nom d'hôte, la version et la chaîne de communauté spécifiés.
   - Boucle sur les models présent dans le fichier config.pl pour récuperer la configuration correspondant au model du PDU ATEN.
   - Récupération du nombre de prise présent pour l'hote.
   - Boucle sur le nombre de prise afin de récuperer les informations sur le statut et le nom des prises et ajoute chaque information au XML.
   - Affiche le XML et ferme la session SNMP.


## Fichier de configuration

Le fichier de configuration permet de spécifier les OIDs à utiliser pour les différents models de PDU. 
Le script utilise ce fichier afin de savoir quelle configuration utilisé pour chaque model de PDU.

Le format du fichier est le suivant :

```perl5
our %modelsAten = (
  "NOM_DU_MODEL" => {
    modelName    => "OID du nom du model",
    outletNumber => "OID du nombre de prises",
    outletName   => "OID du nom des prises (sans le dernier chiffre qui correspond a l'ID de la prise) ",
    outletStatus => "OID du status des prises (sans le dernier chiffre qui correspond a l'ID de la prise) ",
    outletId     => "OID de la table contenant les ids des prises",
  }
);
```

Exemple de configuration : 

```perl5
our %modelsAten = (
    "PE6108G" => {
        modelName    => ".1.3.6.1.4.1.21317.1.3.2.2.2.1.1.0",
        outletNumber => "1.3.6.1.4.1.21317.1.3.2.2.2.1.13.0",
        outletName   => ".1.3.6.1.4.1.21317.1.3.2.2.2.2.10.1.2",
        outletStatus => "1.3.6.1.4.1.21317.1.3.2.2.2.1.5.1.2",
        outletId     => "1.3.6.1.4.1.21317.1.3.2.2.2.1.5.1.1"
    }
);
```

## Gestion des erreurs 

| Cas d'erreurs                                                                                        | Message d'erreur                                                                                             |
|------------------------------------------------------------------------------------------------------|--------------------------------------------------------------------------------------------------------------|
| Le paramètre `--hostname` n'est pas fourni.                                                          | Vous devez fournir un hostname (--hostname)                                                                  |
| Le paramètre `--snmp-community` n'est pas fourni.                                                    | Vous devez fournir une communauté (--snmp-community)                                                         |
| Le paramètre `--snmp-version` n'est pas fourni.                                                      | Vous devez fournir une version snmp (--snmp-version)                                                         |
| La version SNMP fournie est invalide.                                                                | Vous devez fournir une version snmp valide (1 ou 2c)                                                         |
| Si une des options `--disco-show` ou `--disco-format` n'est pas fournie.                             | Vous devez définir une option (--disco-show ou --disco-format)                                               |
| Si les deux options `--disco-show` et `--disco-format` sont fournies en même temps.                  | Vous devez définir une seule option (--disco-show ou --disco-format) et non les deux en même temps           |
| Si la session SNMP avec l'hôte est en erreur.                                                        | Une erreur est apparue lors de la connexion SNMP: $error                                                     |
| Si le modèle PDU pour l'hôte SNMP n'est pas défini dans la configuration.                            | L'hôte que vous recherchez ne correspond à aucun modèle PDU Aten disponible dans la configuration            |
| Si les requêtes sur le nombre, le statut ou le nom des prises est en erreur                          | Une erreur est apparu lors de la requete pour : $libelle, erreur : $erreurDeSession" ou "Impossible de récupérer la valeur de : $libelle : avec l'OID : $oid"|
                                                                                                                                             
