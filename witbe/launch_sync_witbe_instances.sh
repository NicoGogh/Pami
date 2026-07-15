#!/bin/bash

# On lance le script Perl en arrière-plan
/usr/bin/perl /usr/lib/centreon/plugins/optnc/witbe/sync_witbe_instances.pl > /dev/null 2>&1 &

# ON COUPE LE CORDON ! Centreon ne pourra plus le suivre.
disown

# On renvoie le statut OK à Centreon
echo "OK - Collecte Witbe lancée en arrière-plan"
exit 0
