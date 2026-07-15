#! /bin/bash
PROGNAME=$(basename $0)
RELEASE="Revision 1.0.0"
SEUIL_WARN=75
SEUIL_CRIT=80

print_usage() {
        echo ""
        echo "$PROGNAME $RELEASE - Mysql cluster ALL REPORT MEMORYUSAGE "
        echo ""
        echo "Usage: $PROGNAME -w -c "
        echo ""
        echo "  -w  Warning threshold in % (default : 75)"
        echo "  Exit with WARNING status if exceeds warn"
        echo "  -c  Critical threshold in % (default : 80)"
        echo "  Exit with CRITICAL status if exceeds crit"
        echo "  -h  Show this page"
        echo ""
    echo "Usage: $PROGNAME"
    echo "Usage: $PROGNAME --help"
    echo ""
    exit 0
}

# Parse parameters
while [ $# -gt 0 ]; do
    case "$1" in
        -h | --help)
            print_usage
            exit 0
            ;;
        -v | --version)
                echo "$RELEASE"
                exit 0
                ;;
        -w | --warning)
                shift
                SEUIL_WARN=$1
                ;;
        -c | --critical)
               shift
                SEUIL_CRIT=$1
                ;;
        *)  echo "Unknown argument: $1"
            print_usage
            exit 3
            ;;
        esac
shift
done

RES=0

NODE1=$(ndb_mgm -e "ALL REPORT MEMORYUSAGE" | awk '{print $6}' | cut  -c1-2  | sed 1d | sed '3,4d' | tr '\n' ' ')
NODE2=$(ndb_mgm -e "ALL REPORT MEMORYUSAGE" | awk '{print $6}' | cut  -c1-2  | sed 1d | sed '1,2d' | tr '\n' ' ')

DATA_NODE1=$( echo $NODE1 | awk '{print $1}')
INDEX_NODE1=$( echo $NODE1 | awk '{print $2}')
DATA_NODE2=$( echo $NODE2 | awk '{print $1}')
INDEX_NODE2=$( echo $NODE2 | awk '{print $2}')

if [ $DATA_NODE1 -gt $SEUIL_WARN ] || [ $INDEX_NODE1 -gt $SEUIL_WARN  ] ; then
  RES=1
fi

if [ $DATA_NODE2 -gt $SEUIL_WARN ] || [ $INDEX_NODE2 -gt $SEUIL_WARN  ] ; then
  RES=1
fi


if [ $DATA_NODE1 -gt $SEUIL_CRIT ] || [ $INDEX_NODE1 -gt $SEUIL_CRIT  ] ; then
  RES=2
fi

if [ $DATA_NODE2 -gt $SEUIL_CRIT ] || [ $INDEX_NODE2 -gt $SEUIL_CRIT  ] ; then
  RES=2
fi

if [ $RES -eq 1 ] ; then
  echo "WARNING: DATA_NODE1=$DATA_NODE1%; INDEX_NODE1=$INDEX_NODE1%; DATA_NODE2=$DATA_NODE2%; INDEX_NODE2=$INDEX_NODE2%; |DATA_NODE1=$DATA_NODE1%;$SEUIL_WARN;$SEUIL_CRIT;0;100 INDEX_NODE1=$INDEX_NODE1%;$SEUIL_WARN;$SEUIL_CRIT;0;100 DATA_NODE2=$DATA_NODE2%;$SEUIL_WARN;$SEUIL_CRIT;0;100 INDEX_NODE2=$INDEX_NODE2%;$SEUIL_WARN;$SEUIL_CRIT;0;100"
  exit $RES
fi

if [ $RES -eq 2 ] ; then
  echo "CRITICAL: DATA_NODE1=$DATA_NODE1%; INDEX_NODE1=$INDEX_NODE1%; DATA_NODE2=$DATA_NODE2%; INDEX_NODE2=$INDEX_NODE2%; |DATA_NODE1=$DATA_NODE1%;$SEUIL_WARN;$SEUIL_CRIT;0;100 INDEX_NODE1=$INDEX_NODE1%;$SEUIL_WARN;$SEUIL_CRIT;0;100 DATA_NODE2=$DATA_NODE2%;$SEUIL_WARN;$SEUIL_CRIT;0;100 INDEX_NODE2=$INDEX_NODE2%;$SEUIL_WARN;$SEUIL_CRIT;0;100"
  exit $RES
fi

echo "OK: DATA_NODE1=$DATA_NODE1%; INDEX_NODE1=$INDEX_NODE1%; DATA_NODE2=$DATA_NODE2%; INDEX_NODE2=$INDEX_NODE2%; |DATA_NODE1=$DATA_NODE1%;$SEUIL_WARN;$SEUIL_CRIT;0;100 INDEX_NODE1=$INDEX_NODE1%;$SEUIL_WARN;$SEUIL_CRIT;0;100 DATA_NODE2=$DATA_NODE2%;$SEUIL_WARN;$SEUIL_CRIT;0;100 INDEX_NODE2=$INDEX_NODE2%;$SEUIL_WARN;$SEUIL_CRIT;0;100"
exit $RES
