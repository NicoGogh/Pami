#!/bin/bash
FILE="/var/lib/centreon/statistics/HC4/HC4-OPTR-CLASSE_R.sta"

/usr/bin/php /usr/lib/centreon/plugins/optnc/hc4-kpi/cron/opt_get_hc4-optr.php
/usr/bin/perl -pi -e 's/(RAA\s=\s+\d*)\n/$1/g' $FILE
/usr/bin/perl -pi -e 's/(RPES=\s+\d*)\n/$1/g' $FILE
/usr/bin/perl -pi -e 's/(RPUA=\s+\d*)\n/$1/g' $FILE
/usr/bin/perl -pi -e 's/(RSES=\s+\d*|\*)\n/$1/g' $FILE
/usr/bin/perl -pi -e 's/(RSUA=\s+\d*)\n/$1/g' $FILE
/usr/bin/perl -pi -e 's/\s{2}\s{4}(\s*)(\d{0,3})(\s+RPA)/  URA=$1$2$3/g' $FILE
