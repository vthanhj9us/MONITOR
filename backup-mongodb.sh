#!/bin/bash

# wait for the check-services tool finish its job first
#sleep 10

DIRNAME=$(dirname $0)
CONFIG=$DIRNAME/config.cfg
CURRENT_SERVER=$(uname -a | awk -F " " '{print $2}')
CURRENT_DATE=$(date +"%Y-%m-%d")
CURRENT_DATETIME=$(date +"%Y/%m/%d %H:%M:%S")
NOTIFY_DOMAIN=$(cat $CONFIG | grep "NOTIFY_DOMAIN" | awk -F "=" '{print $2}')
CURRENT_DATETIME_STR=$(date +"%Y-%m-%d.%H:%M:%S")
LOG_FILE=$DIRNAME/logs/backup-mongodb.$CURRENT_DATE.log
BACKUP_FILE_NAME=/home/oper/backup_mongodb/mongo.$CURRENT_DATETIME_STR.gz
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

# main loop
/usr/bin/mongodump --uri="mongodb://mxv-ms-db-01:27017,mxv-ms-db-02:27017,mxv-ms-app-05:27017/?replicaSet=rs0&readPreference=secondary" --archive=$BACKUP_FILE_NAME --gzip

sleep 10

if [[ -n $(ls $BACKUP_FILE_NAME) ]]; then
    echo "$CURRENT_DATETIME INFO server=$CURRENT_SERVER, status=successful, filename=$BACKUP_FILE_NAME" >> $LOG_FILE
    sendNotification NEWGEN "[BACKUP M-SYSTEM @ $ENV] :: $CURRENT_SERVER :: Backup MongoDB successful" "$CURRENT_DATETIME INFO server=$CURRENT_SERVER, status=successful, filename=$BACKUP_FILE_NAME"
else
    echo "$CURRENT_DATETIME WARN server=$CURRENT_SERVER, status=failure" >> $LOG_FILE
    sendNotification NEWGEN "[BACKUP M-SYSTEM @ $ENV] :: $CURRENT_SERVER :: Backup MongoDB failure" "$CURRENT_DATETIME WARN server=$CURRENT_SERVER, status=failure"
fi

# Remove old file backup
echo "Remove backup file older than 3 days -> Start!"
find /home/oper/backup_mongodb -type f -mtime +3 -delete
echo "Remove backup file older than 3 days -> Done!"

exit 0;
