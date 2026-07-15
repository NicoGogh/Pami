#!/bin/bash

# script de supervision custom pour l'appli Extranet-CX
# VGI 19/05/2015
#
# avec des commandes CURL, on rejoue le mecanisme d'authentification via la brique de securite ALU
# on recupere une page statique qui n'est accessible qu'après l'authentification reussie
# et on compare hash MD5 du resultat avec une valeur de reference
#
# pre-requis:
# - extranet-cx.opt.nc doit etre resolu dans /etc/hosts: 202.87.129.29   extranet-cx.opt.nc
# - le script doit pouvoir ecrire dans /tmp

# variables

URL_LOGIN="https://extranet-cx.opt.nc/CustCare/func/wcs/Login.jsp"
URL_TEST="https://extranet-cx.opt.nc/CustCare/func/wcs/About.jsp "
WORKDIR="/tmp"
MD5_OK="42910f5bd8fbddb9e36f8ebb1bba4199"

# codes retour Nagios

STATE_OK=0
STATE_WARNING=1
STATE_CRITICAL=2
STATE_UNKNOWN=3

# premiere connexion pour recuperer le cookie de session
curl -s -k $URL_LOGIN -c $WORKDIR/cookie1.txt -o /dev/null

# deuxieme connexion qui donne le cookie de session et recupere le coolie d'authentification
curl -s -k $URL_LOGIN -b $WORKDIR/cookie1.txt --data "&j_username=SUPCX&j_password=XXXXXXXX&Submit=&nbsp;&nbsp;OK&nbsp;&nbsp;&nbsp;" -c $WORKDIR/cookie2.txt -o /dev/null

# troisieme connexion pour tester la page statique apres authentification, qui renvoie un 302
curl -s -k $URL_TEST -b $WORKDIR/cookie2.txt -o /dev/null

# quatrieme connexion pour enfin tester la page statique sans 302, avec hash MD5
RES=`curl -s -k $URL_TEST -b $WORKDIR/cookie2.txt | md5sum | cut -d " " -f 1`

# suppression des cookies
rm -f $WORKDIR/cookie1.txt
rm -f $WORKDIR/cookie2.txt

# comparaison du hash obtenu avec celui de reference
if [ $RES != $MD5_OK ]
then
    echo "CRITICAL : check https://extranet-cx.opt.nc"
    exit $STATE_CRITICAL
else
    echo "OK: Comparaison HASH correct"
    exit $STATE_OK
fi
