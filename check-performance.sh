#!/bin/bash

# wait for the check-services tool finish its job first
#sleep 10

DIRNAME=$(dirname $0)
CONFIG=$DIRNAME/config.cfg
CURRENT_SERVER=$(uname -a | awk -F " " '{print $2}')
CURRENT_DATE=$(date +"%Y-%m-%d")
CURRENT_DATETIME=$(date +"%Y/%m/%d %H:%M:%S")
NOTIFY_DOMAIN=$(cat $CONFIG | grep "NOTIFY_DOMAIN" | awk -F "=" '{print $2}')
LOG_FILE=$DIRNAME/logs/check-performance.$CURRENT_DATE.log
CPU_WARNING=$(cat $CONFIG | grep "CPU_WARNING" | awk -F "=" '{print $2}')
MEM_WARNING=$(cat $CONFIG | grep "MEM_WARNING" | awk -F "=" '{print $2}')
STORAGE_WARNING=$(cat $CONFIG | grep "STORAGE_WARNING" | awk -F "=" '{print $2}')
ENV=$(cat $CONFIG | grep "ENV=" | awk -F "=" '{print $2}')

function sendNotification {
        SERVICE=$1
        SUBJECT=$2
        CONTENT=$3

        # get list email user
        QTY_EMAIL=$(cat $CONFIG | grep "$SERVICE=EMAIL_LIST" | awk -F "=" '{print $3}' | awk -F "-" 'END{print NF}')    
        # send email
        for ((i=1;i<=$QTY_EMAIL;i++)); do
            RECIPIENT=$(cat $CONFIG | grep "$SERVICE=EMAIL_LIST" | awk -F "=" '{print $3}' | awk -v a=$i -F "-" '{print $a}')
            curl -X "POST" -H "Authorization: Bearer a95e60eab94d21e0c994ef714ecec8acc8cbe49a9c8815064c5f98baec24eef6" -H "Content-Type: application/json" -d "{\"subject\":\"$SUBJECT\",\"bodyStr\":\"$CONTENT\",\"listmsisdn\":{\"emails\":[\"$RECIPIENT\"]}}" "$NOTIFY_DOMAIN/notify/handle-email"
        done
}

FLAG="ok"

# check CPU usage
echo "$(mpstat | grep all)"
CPU_AVAIL=$(mpstat | grep all | awk -F " " '{print $13}')
echo "$CPU_AVAIL"
CPU_USAGE=$(echo 100 $CPU_AVAIL | awk '{ printf "%.0f", $1 - $2 }')
echo "$CPU_USAGE"
if [[ $CPU_USAGE -gt $CPU_WARNING ]]; then
    FLAG="notok"
fi

# check MEM usage
MEM_USAGE=$(free |grep Mem)
MEM_TOTAL=$(echo $MEM_USAGE | awk -F " " '{print $2}')
MEM_AVAIL=$(echo $MEM_USAGE | awk -F " " '{print $7}')
MEM_USAGE=$((($MEM_TOTAL - $MEM_AVAIL) * 100 / $MEM_TOTAL ))
if [[ $MEM_USAGE -gt $MEM_WARNING ]]; then
    FLAG="notok"
fi

# check storage usage
STR_ROOT_USAGE=$(df | grep root)
if [[ -n $STR_ROOT_USAGE ]]; then
    STR_ROOT_TOTAL=$(echo $STR_ROOT_USAGE | awk -F " " '{print $2}')
    STR_ROOT_USED=$(echo $STR_ROOT_USAGE | awk -F " " '{print $3}')
    STR_ROOT_USAGE=$(( $STR_ROOT_USED * 100 / $STR_ROOT_TOTAL ))
    if [[ $STR_ROOT_USAGE -gt $STORAGE_WARNING ]]; then
        FLAG="notok"
    fi
fi
STR_HOME_USAGE=$(df | grep home)
if [[ -n $STR_HOME_USAGE ]]; then
    STR_HOME_TOTAL=$(echo $STR_HOME_USAGE | awk -F " " '{print $2}')
    STR_HOME_USED=$(echo $STR_HOME_USAGE | awk -F " " '{print $3}')
    STR_HOME_USAGE=$(( $STR_HOME_USED * 100 / $STR_HOME_TOTAL ))
    if [[ $STR_HOME_USAGE -gt $STORAGE_WARNING ]]; then
        FLAG="notok"
    fi
fi

if [[ $FLAG == "ok" ]]; then
    echo "$CURRENT_DATETIME INFO server=$CURRENT_SERVER, cpu=$CPU_USAGE%, mem=$MEM_USAGE%, storage_root=$STR_ROOT_USAGE%, storage_home=$STR_HOME_USAGE%" >> $LOG_FILE
else
    echo "$CURRENT_DATETIME WARN server=$CURRENT_SERVER, cpu=$CPU_USAGE%, mem=$MEM_USAGE%, storage_root=$STR_ROOT_USAGE%, storage_home=$STR_HOME_USAGE%" >> $LOG_FILE
    sendNotification NEWGEN "[ALERT M-SYSTEM @ $ENV] :: $CURRENT_SERVER :: Performance (CPU/MEM/STORAGE) usage exceeds threshold" "$CURRENT_DATETIME WARN server=$CURRENT_SERVER, cpu=$CPU_USAGE%, mem=$MEM_USAGE%, storage_root=$STR_ROOT_USAGE%, storage_home=$STR_HOME_USAGE%"
fi

exit 0;