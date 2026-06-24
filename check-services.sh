#!/bin/bash

# wait for the check-services tool finish its job first
#sleep 10

DIRNAME=$(dirname $0)
CONFIG=$DIRNAME/config.cfg
CURRENT_SERVER=$(uname -a | awk -F " " '{print $2}')
CURRENT_DATE=$(date +"%Y-%m-%d")
CURRENT_DATETIME=$(date +"%Y/%m/%d %H:%M:%S")
NOTIFY_DOMAIN=$(cat $CONFIG | grep "NOTIFY_DOMAIN" | awk -F "=" '{print $2}')
LOG_FILE=$DIRNAME/logs/check-services.$CURRENT_DATE.log
TIMEOUT=10
PM2_BIN=$(cat $CONFIG | grep "PM2_BIN" | awk -F "=" '{print $2}')
JAVA_BIN=$(cat $CONFIG | grep "JAVA_BIN" | awk -F "=" '{print $2}')
PHP_BIN=$(cat $CONFIG | grep "PHP_BIN" | awk -F "=" '{print $2}')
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

function checkInstanceAutoRestart {
        INST_NAME=$1
        URL=$2

        curl -m $TIMEOUT $URL >> $DIRNAME/$INST_NAME.autorestart.temp

        STATUS=$(jq .status $DIRNAME/$INST_NAME.autorestart.temp)
        CONN_STATE=$(jq .data.connectionState $DIRNAME/$INST_NAME.autorestart.temp)
        LOGON=$(jq .data.logon $DIRNAME/$INST_NAME.autorestart.temp)

        STATUS=$(echo $STATUS | sed "s/\"//g")
        if [[ $STATUS == "ok" ]]; then
                sendNotification NEWGEN "[ALERT M-SYSTEM @ $ENV] :: $CURRENT_SERVER :: $INST_NAME autorestart ok" "$CURRENT_DATETIME INFO server=$CURRENT_SERVER, instance=$INST_NAME, status=$STATUS, connectionState=$CONN_STATE, logon=$LOGON"
        else
                sendNotification NEWGEN "[ALERT M-SYSTEM @ $ENV] :: $CURRENT_SERVER :: $INST_NAME autorestart fail" "$CURRENT_DATETIME WARN server=$CURRENT_SERVER, instance=$INST_NAME, status=$STATUS, connectionState=$CONN_STATE, logon=$LOGON"
        fi
}

function checkAnInstance {
        INST_NAME=$1
        URL=$2
        APP_TYPE=$3
        ID=$4

        curl -m $TIMEOUT $URL >> $DIRNAME/$INST_NAME.temp

        STATUS=$(jq .status $DIRNAME/$INST_NAME.temp)
        CONN_STATE=$(jq .data.connectionState $DIRNAME/$INST_NAME.temp)
        LOGON=$(jq .data.logon $DIRNAME/$INST_NAME.temp)

        STATUS=$(echo $STATUS | sed "s/\"//g")
        if [[ $STATUS == "ok" ]]; then
                echo "$CURRENT_DATETIME INFO server=$CURRENT_SERVER, instance=$INST_NAME, status=$STATUS, connectionState=$CONN_STATE, logon=$LOGON" >> $LOG_FILE
        else
                echo "$CURRENT_DATETIME WARN server=$CURRENT_SERVER, instance=$INST_NAME, status=$STATUS, connectionState=$CONN_STATE, logon=$LOGON" >> $LOG_FILE
                sendNotification NEWGEN "[ALERT M-SYSTEM @ $ENV] :: $CURRENT_SERVER :: $INST_NAME is offline" "$CURRENT_DATETIME WARN server=$CURRENT_SERVER, instance=$INST_NAME, status=$STATUS, connectionState=$CONN_STATE, logon=$LOGON"
                if [[ $APP_TYPE == "nodejs" ]]; then
                    $PM2_BIN restart $ID
                fi
                if [[ $APP_TYPE == "java" ]]; then
                    $JAVA_BIN restart $ID
                fi
                if [[ $APP_TYPE == "php" ]]; then
                    $PHP_BIN restart $ID
                fi 
                sleep 10
                checkInstanceAutoRestart $INST_NAME $URL
        fi
}

# main loop
PIDARRAY=()

cat $CONFIG | grep "INSTANCE_NAME=$CURRENT_SERVER" | grep -v "#" >> $DIRNAME/check-instances-list.temp
while IFS='' read -r line || [[ -n "$line" ]]; do
        INSTANCE_NAME=$(echo $line | awk -F "=" '{print $3}')
        URL=$(echo $line | awk -F "=" '{print $4}')
        APP_TYPE=$(echo $line | awk -F "=" '{print $5}')
        ID=$(echo $line | awk -F "=" '{print $6}')
        checkAnInstance $INSTANCE_NAME $URL $APP_TYPE $ID &
        PIDARRAY+=("$!")
done < $DIRNAME/check-instances-list.temp

wait ${PIDARRAY[@]}

rm $DIRNAME/*.temp

exit 0;