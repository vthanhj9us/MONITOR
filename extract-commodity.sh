# ROOT
DIRNAME=$(dirname $0)
CONFIG=$DIRNAME/config.cfg
NOTIFY_DOMAIN=$(cat $CONFIG | grep "NOTIFY_DOMAIN" | awk -F "=" '{print $2}')

# SYSTEM_AM_LOG_INFO
ROLE=$(cat $CONFIG | grep "COMMODITY_EXTRACT=" | grep -v "#" | awk -F "=" '{print $2}')
SERV_NAME=$(cat $CONFIG | grep "COMMODITY_EXTRACT" | grep -v "#" | awk -F "=" '{print $3}')
LOG_DIR=$(cat $CONFIG | grep "COMMODITY_EXTRACT" | grep -v "#" | awk -F "=" '{print $4}')
EXT_ZIP=$(cat $CONFIG | grep "COMMODITY_EXTRACT" | grep -v "#" | awk -F "=" '{print $5}')
DAY_CNT=$(cat $CONFIG | grep "COMMODITY_EXTRACT" | grep -v "#" | awk -F "=" '{print $6}')
SLAVE_ID_NAME=$(cat $CONFIG | grep "COMMODITY_EXTRACT=" | grep -v "#" | awk -F "=" '{print $7}')
SLAVE_SV_NAME=$(cat $CONFIG | grep "COMMODITY_EXTRACT=" | grep -v "#" | awk -F "=" '{print $8}')
SLAVE_CM_DIR_EXTRACT=$(cat $CONFIG | grep "COMMODITY_EXTRACT=" | grep -v "#" | awk -F "=" '{print $9}')

# APP_INFO
APP=$(uname -a | awk -F " " '{print $2}')
ENV=$(cat $CONFIG | grep "ENV=" | awk -F "=" '{print $2}')

# DATE 
DATE_FORMAT="%Y-%m-%d %H:%M:%S.%3N"
EXTRACT_DATE=$(date -d "$DAY_CNT day" +"%Y-%m-%d")
CURRENT_DATE=$(date +"%Y-%m-%d")

# LOG_INFO
LOG_BASH_DIRECTORY="$DIRNAME/logs"
LOG_BASH_FILE="$LOG_BASH_DIRECTORY/extract_commodity.$CURRENT_DATE.log"
LOG_PATTERN="$EXT_ZIP.$EXTRACT_DATE*"

# COMMODITY_LIST
CM_DIR_EXTRACT="$DIRNAME/files"
CM_LIST=$(cat $CONFIG | grep "COMMODITY_LIST=" | awk -F "=" '{print $2}')

# EMAIL_INFO
EMAIL_LIST=$(cat $CONFIG | grep "COMMODITY_EMAIL" | awk -F "=" '{print $2}')
SUBJECT="Danh sách TKGD gán hàng hóa ngày $EXTRACT_DATE"
BODY="NEWGEN"

function print_log {
  echo "$(date +"$DATE_FORMAT"), $1, SERV=$2: $3" >> $LOG_BASH_FILE
}

function unzip_file {

  if [ ! -d "$LOG_DIR" ]; then
    # Control will enter here if $DIRECTORY doesn't exist.
    print_log ERROR $SERV_NAME "Not found FOLDER $LOG_DIR to UNZIP file"
    return 1
  fi

  find $LOG_DIR -iname $LOG_PATTERN -type f | grep ".gz" | while read fname; do
    print_log INFO $SERV_NAME "Unzip $(basename $fname) ..."
    gunzip $fname
    print_log INFO $SERV_NAME "Unzip $(basename $fname) -> Ok!"
  done 
}

function zip_file {

  if [ ! -d "$LOG_DIR" ]; then
    # Control will enter here if $DIRECTORY doesn't exist.
    print_log ERROR $SERV_NAME "Not found FOLDER $LOG_DIR to ZIP file"
    return 1
  fi

  find $LOG_DIR -iname $LOG_PATTERN -type f | grep -v ".gz" | while read fname; do
    print_log INFO $SERV_NAME "Begin Zip $(basename $fname) ..."
    gzip $fname
    print_log INFO $SERV_NAME "End Zip $(basename $fname) -> Ok!"
  done 
}

function extract_investor {

	COMMODITY=$1
	if [ ! -d "$LOG_DIR" ]; then
		# Control will enter here if $DIRECTORY doesn't exist.
		print_log ERROR $SERV_NAME "Not found FOLDER $LOG_DIR to Extract file for Commodity $COMMODITY"
		return 1
	fi

    print_log INFO $SERV_NAME "Extract investor of Commodity $COMMODITY => Process ..."

	find $LOG_DIR -iname $LOG_PATTERN -type f | grep -v ".gz" | while read fname; do
	    print_log INFO $SERV_NAME "Craw investor for commodity $COMMODITY in file $(basename $fname)"

		cat $fname | grep createInvestorCommoditiesSetting | grep $COMMODITY | awk -F "/" '{print $5}' >> $CM_DIR_EXTRACT/$COMMODITY.$EXTRACT_DATE.txt

	done 

	remove_empty_file $CM_DIR_EXTRACT/$COMMODITY.$EXTRACT_DATE.txt

    print_log INFO $SERV_NAME "Extract investor of Commodity $COMMODITY => Done!"
}

function remove_empty_file {
	COMMODITY_FILE=$1

	if [ -s $COMMODITY_FILE ]
	then
	    print_log INFO $SERV_NAME "FOUND investor in file $(basename $COMMODITY_FILE)"
	else
	    print_log INFO $SERV_NAME "NOT FOUND investor in file $(basename $COMMODITY_FILE)"

		if [ -f $COMMODITY_FILE ]
		then
		    print_log INFO $SERV_NAME "REMOVE file $(basename $COMMODITY_FILE)"
	    	rm $COMMODITY_FILE
	    fi
	fi
}

function process {
	# Declare Array with File export
	ATT_ARR=()

	# Split commodity list seperate by comma
 	IFS="," read -ra CM_ARRAY <<< "$CM_LIST"
    print_log INFO $SERV_NAME "Commodity array: ${CM_ARRAY[*]}"

	#Unzip old file
	unzip_file 

    for COMMODITY in ${CM_ARRAY[@]}
	do
    	# Extract investor to file
		extract_investor $COMMODITY

		#MASTER ONLY merge from slave
		master_merge_investor $COMMODITY

		# Add to Array if file exist
		if [ -f $CM_DIR_EXTRACT/$COMMODITY.$EXTRACT_DATE.txt ]; then
			ATT_ARR+=("$CM_DIR_EXTRACT/$COMMODITY.$EXTRACT_DATE.txt")
		else 
		    print_log INFO $SERV_NAME "Not Found Investor in Commodity $COMMODITY!"
		fi
	done

	# Zip old file
	zip_file

	#MASTER ONLY send email
	master_handle_attach
}

# MASTER_ONLY MERGE SLAVE
function master_merge_investor {
	if [[ "$ROLE" == "MASTER" && "$SLAVE_ID_NAME" != "0" ]]; then
		COMMODITY=$1		

		REMOTE_ID="$SLAVE_ID_NAME@$SLAVE_SV_NAME"
		REMOTE_PATH="$SLAVE_CM_DIR_EXTRACT/$COMMODITY.$EXTRACT_DATE.txt"
		LOCAL_PATH="$CM_DIR_EXTRACT/$COMMODITY.$EXTRACT_DATE.txt"

		if ssh $REMOTE_ID "[ -f $REMOTE_PATH ]"
		then
    		print_log INFO $SERV_NAME "[MASTER] FOUND $REMOTE_PATH in slave $REMOTE_ID"
    		ssh $REMOTE_ID cat $REMOTE_PATH >> $LOCAL_PATH
		else
    		print_log INFO $SERV_NAME "[MASTER] NOT FOUND $REMOTE_PATH in slave $REMOTE_ID"
		fi
	fi 
}

# MASTER_ONLY SEND EMAIL
function master_handle_attach {
	if [[ "$ROLE" == "MASTER" && "${#ATT_ARR[@]}" > 0 ]]; then
		remove_duplicate_line

    	print_log INFO $SERV_NAME "[MASTER] List File to send email: ${ATT_ARR[*]}"
    	print_log INFO $SERV_NAME "[MASTER] Send email to $EMAIL_LIST"
    	print_log INFO $SERV_NAME "[MASTER] POST WEBSERVICE Result Response: $(send_email_webservice $(convert_mail_list_json) $(convert_attach_json))"

    	remove_temp_file
	fi 
}

function convert_mail_list_json {
 	IFS="," read -ra EMAIL_ARR <<< "$EMAIL_LIST"

    EMAIL_ARR_JSON=()

    for EMAIL in ${EMAIL_ARR[@]}
	do
		EMAIL_ARR_JSON+=("\"$EMAIL\"")
	done

	echo $(join , ${EMAIL_ARR_JSON[@]})
}

function convert_attach_json {
	FILE_ARR_JSON=()

	for ATT in ${ATT_ARR[@]}
	do
		FILE_ARR_JSON+=("{\"filename\":\"$(basename $ATT)\",\"content\":\"$(base64 -w 0 $ATT.tmp)\"}")
	done

	echo $(join , ${FILE_ARR_JSON[@]})
}

function send_email_webservice {
	DATA_POST="{\"subject\":\"$SUBJECT\",\"bodyStr\":\"$BODY\",\"listmsisdn\":{\"emails\":[$1]},\"files\":[$2]}"

	print_log INFO $SERV_NAME "[MASTER] POST WEBSERVICE Request Body: $DATA_POST"

    curl -X "POST" -H "Authorization: Bearer a95e60eab94d21e0c994ef714ecec8acc8cbe49a9c8815064c5f98baec24eef6" -H "Content-Type: application/json" -d "$DATA_POST" "$NOTIFY_DOMAIN/notify/handle-email"
}

function remove_temp_file {
	print_log INFO $SERV_NAME "[MASTER] Remove Temp File"
	rm $CM_DIR_EXTRACT/*txt*

	if [[ "$SLAVE_ID_NAME" != "0" ]]; then
		ssh $REMOTE_ID rm $SLAVE_CM_DIR_EXTRACT/*txt*
	fi
}

function remove_duplicate_line {
    for FILE in ${ATT_ARR[@]}
	do
		sort -u $FILE > $FILE.tmp
	done
}

function join { 
	local IFS="$1"; shift; echo "$*"; 
}

echo "---------------------------------------------------------------------------------------" >> $LOG_BASH_FILE
print_log INFO $SERV_NAME "EXTRACT INVESTOR BY COMMODITY TOOL WITH ROLE: $ROLE ON ENV: $ENV"
process
print_log INFO $SERV_NAME "END PROCESS!"
echo "---------------------------------------------------------------------------------------" >> $LOG_BASH_FILE
