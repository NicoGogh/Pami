#!/bin/bash

if [ $(hostname) == 'sli-centreon-c2-prd' ]; then
   if [ $(ls /var/lib/centreon-broker/ | wc -l) -lt 4 ]; then
      echo "le broker ne contient pas de fichiers de retention en attente"
      exit 0
   elif [ $(ls /var/lib/centreon-broker/ | wc -l) -gt 3 -a $(ls /var/lib/centreon-broker/ | wc -l) -lt 5 ]; then
      echo "le broker contient un fichier de retention en attente"
      exit 1
   else
      echo "le broker contient plusieurs fichiers de retention en attente"
      exit 2
   fi
elif [ $(hostname) == 'sli-centreon-c1-prd' ]; then
   if [ $(ls /var/lib/centreon-broker/ | wc -l) -lt 3 ]; then
      echo "le broker ne contient pas de fichiers de retention en attente"
      exit 0
   elif [ $(ls /var/lib/centreon-broker/ | wc -l) -gt 2 -a $(ls /var/lib/centreon-broker/ | wc -l) -lt 4 ]; then
      echo "le broker contient un fichier de retention en attente"
      exit 1
   else
      echo "le broker contient plusieurs fichiers de retention en attente"
      exit 2
   fi
fi

