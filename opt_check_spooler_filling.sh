#!/bin/bash

if [ $(ls /var/spool/centreontrapd/ | wc -l) -lt 10 ]; then
        echo "le spooler contient moins de 10 traps en attente"
        exit 0
elif [ $(ls /var/spool/centreontrapd/ | wc -l) -gt 10 -a $(ls /var/spool/centreontrapd/ | wc -l) -lt 20 ]; then
        echo "le spooler contient entre 10 et 20 traps en attente"
        exit 1
else
        echo "le spooler contient plus de 20 traps en attente"
        exit 2
fi
