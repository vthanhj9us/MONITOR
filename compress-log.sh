#!/bin/bash

if [ ! -f "$CONFIG" ]; then
  echo "Config not found: $CONFIG"
  exit 1
fi

DIRNAME=$(dirname $0)
CONFIG=$DIRNAME/config.cfg
DATE_FORMAT="%Y-%m-%d %H:%M:%S.%3N"
CURRENT_DATE=$(date +"%Y-%m-%d")
LOG_DIRECTORY="$DIRNAME/logs"
LOG_FILE="$LOG_DIRECTORY/compress-log.$CURRENT_DATE.log"
APP=$(uname -a | awk -F " " '{print $2}')
ENV=$(cat $CONFIG | grep "ENV=" | awk -F "=" '{print $2}')

if [ ! -d "$LOG_DIRECTORY" ]; then
  mkdir -p "$LOG_DIRECTORY"
fi

function zip_file {
  LOG_DIR=$1
  EXT_ZIP=$2
  DAY_CNT=$3
  SERV_NAME=$4

  find $LOG_DIR -iname $EXT_ZIP -mtime $DAY_CNT -type f | grep -v '\.gz$' | while read fname; do
    print_log INFO $SERV_NAME "Begin Zip $(basename $fname) ..."
    if gzip "$fname"; then
      print_log INFO "$SERV_NAME" "End Zip $(basename "$fname") -> Ok!"
    else
      print_log ERROR "$SERV_NAME" "Zip $(basename "$fname") -> Failed!"
    fi
  done 
}

function unzip_file {
  LOG_DIR=$1
  EXT_ZIP=$2
  DAY_CNT=$3
  SERV_NAME=$4

  if [ ! -d "$LOG_DIR" ]; then
    # Control will enter here if $DIRECTORY doesn't exist.
    print_log ERROR $SERV_NAME "Not found $LOG_DIR"
    return 1
  fi

  find "$LOG_DIR" -iname "$EXT_ZIP" -mtime +"$DAY_CNT" -type f | while read fname; do
    print_log INFO $SERV_NAME "Unzip $(basename $fname) ..."
    gunzip $fname
    print_log INFO $SERV_NAME "Unzip $(basename $fname) -> Ok!"
  done 
}

function print_log {
  echo "$(date +"$DATE_FORMAT"), $1, APP=$APP, SERV=$2: $3" >> $LOG_FILE
}

print_log INFO $ENV "LOGBACK TOOL use config: $ENV"

cat $CONFIG | grep "INSTANCE_NAME=$APP=" | grep -v "#" | while read -r fname; do
    SERV_NAME=$(echo $fname | awk -F "=" '{print $3}')
    LOG_DIR=$(echo $fname | awk -F "=" '{print $7}')
    EXT_ZIP=$(echo $fname | awk -F "=" '{print $8}')
    DAY_CNT=$(echo $fname | awk -F "=" '{print $9}')
    # Check if declare log directory
    if [ ! -z "$LOG_DIR" ]; then
      zip_file $LOG_DIR $EXT_ZIP $DAY_CNT $SERV_NAME
    fi
done 

print_log INFO $ENV "END PROCESS!"
