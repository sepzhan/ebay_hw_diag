#!/bin/bash

set -o pipefail

ACTION=$1
ARG2=$2
ARG3=$3
ALL_ARGS=$@
MYPID=$$
WORK_DIR=/tmp/hw-diag
OUTPUT=txt

if [[ $1 = *[[:space:]]* ]]; then
   ACTION=`echo $1 | cut -d ' ' -f1`
   ARG2=`echo $1 | cut -d ' ' -f2`
   ARG3=`echo $1 | cut -d ' ' -f3`
fi

# Used for background jobs
JOB_FILE=${WORK_DIR}/run_job
BG_JOB_FILE=${WORK_DIR}/bg_run_pid
STATUS_FILE="${WORK_DIR}/status.${MYPID}"
LIVE_HOST="true"

###############################################
initialize() {
    JOB_CTRL='fg'
   
    [ -d ${WORK_DIR} ] || mkdir $WORK_DIR
   
    if [[ "$ARG2" =~ ^[[:digit:]]+$ ]]; then
       JOBID=$ARG2
    fi

    #if [ "$ARG2" == "json" ] || [ "$ARG3" == "json" ]; then
    #   OUTPUT="json"
    #fi
    if [[ "$ACTION" =~ ^bg ]]; then
       JOB_CTRL="bg"
    fi

    for i in $*; do
        if [[ "$i" == "json" ]]; then
            OUTPUT="json"
        elif [[ "$i" == "warm-cache" ]]; then
            LIVE_HOST="false"
        fi
    done
}
###############################################
usage() {
    echo "Usage: $0 {bg-run|job-status}"
    echo "Optional: <json> report status in json format"
    exit 0
}
###############################################
print_status() {

    if [[ ! -z $FAILURE_MSG ]]; then
        FAILURE_MSG="$(sed s/^://g <<<$FAILURE_MSG)"
    fi

    if [ "$STATUS" = "success" ] && [ "$OUTPUT" = "json" ]; then
        RESULT="json_output: {\"status\":\"${STATUS}\"}"
    elif [ "$STATUS" != "success" ] && [ "$OUTPUT" = "json" ]; then
        RESULT="json_output: {\"status\":\"${STATUS}\", \"failure_msg\":\"${FAILURE_MSG}\"}"
    elif [ "$STATUS" = "success" ] && [ "$OUTPUT" != "json" ]; then
        RESULT="status=$STATUS"
    elif [ "$STATUS" != "success" ] && [ "$OUTPUT" != "json" ]; then
        RESULT="Status: $STATUS  Error: $FAILURE_MSG"
    fi

    echo $RESULT
}
################################################
show_job_status() {
    STATUS_FILE="${WORK_DIR}/status.${JOB}"
    if [ -f $STATUS_FILE ]; then
        cat $STATUS_FILE
    else
        STATUS='failed'
        FAILURE_MSG="Cannot find status file with jobid $JOB"
        #check_failed_status
        print_status
    fi
}
###############################################
is_job_running() {
    if [ -f $JOB_FILE ]; then
        if [ -f $BG_JOB_FILE ]; then
            BG_PROC=`cat $BG_JOB_FILE`
            if [ -d /proc/$BG_PROC ]; then
                JOB=`cat $JOB_FILE`
                return 0
            else
                return 1
            fi
        else
            return 1
        fi
    else 
        return 1
    fi
}
###############################################
check_disk() {
    JOB_CTRL=${1:-fg}
    DISK_STATUS="success"

    wget https://git.vip.ebay.com/dca/hw-diag/raw/master/disk/diskHealthcheck.sh -O $WORK_DIR/diskHealthcheck.sh
    chmod +x $WORK_DIR/diskHealthcheck.sh
    timeout 300 $WORK_DIR/diskHealthcheck.sh > $WORK_DIR/diskHealth.json
    DISK_ERROR=`cat $WORK_DIR/diskHealth.json | jq .disk_check_result.disk_error`
    if [ $? -ne 0 ]; then
        cat $WORK_DIR/diskHealth.json | grep "\"disk_error\":true" > /dev/null
        if [ $? -eq 0 ]; then
            DISK_ERROR="true"
        else
            DISK_ERROR="false"
        fi
    fi

    if [ "$DISK_ERROR" = "true" ]; then
        FAILED_DISK_INFO=`cat $WORK_DIR/diskHealth.json | jq .failed_disk_info`
        FAILED_DISK_INFO="$(sed s/\"//g <<<$FAILED_DISK_INFO)"
        FAILURE_MSG="${FAILURE_MSG} Disk failure: $FAILED_DISK_INFO" 
        DISK_STATUS="failed"
    elif [ "$DISK_ERROR" = "false" ]; then
        DISK_STATUS="success"
    else 
        DISK_STATUS="inconclusive"
        FAILURE_MSG="${FAILURE_MSG} Failed to obtain status from disk diagnostics"
    fi

    if [ "$LIVE_HOST" = "false" ]; then
       echo "Running disk write tests" > /tmp/wtest.txt
    fi



}
###############################################
check_memory() {
    JOB_CTRL=${1:-fg}
    MEMORY_STATUS="success"

    ipmitool sel elist | grep "Memory" | grep "Uncorrectable ECC" > /dev/null
    if [ $? -eq 0 ]; then
        ipmitool sel clear
    fi

    wget https://git.vip.ebay.com/dca/hw-diag/raw/master/memory/memoryCheck.sh -O $WORK_DIR/memoryCheck.sh
    chmod +x $WORK_DIR/memoryCheck.sh
    $WORK_DIR/memoryCheck.sh > $WORK_DIR/memoryCheck.log
    cat $WORK_DIR/memoryCheck.log | grep "^status" > /dev/null
    if [ $? -eq 0 ]; then
        MEMORY_STATUS=`cat $WORK_DIR/memoryCheck.log | grep "^status" | cut -d= -f2` 
        if [ "$MEMORY_STATUS" != "success" ]; then
            MSG=`cat $WORK_DIR/memoryCheck.log | grep "^failure_msg" | cut -d= -f2`
            FAILURE_MSG="${FAILURE_MSG} Memory: $MSG"
        fi
    else
        MEMORY_STATUS="inconclusive"
        FAILURE_MSG="${FAILURE_MSG} Memory: failed to run memoryCheck.sh script"
    fi
}
###############################################
run_job() {
    JOB_CTRL=${1:-fg}
    echo $MYPID > $JOB_FILE
    echo $BASHPID > $BG_JOB_FILE
   
    if [ "$JOB_CTRL" = "bg" ]; then
         echo "json_output: {\"status\":\"in_progress\"}" > $STATUS_FILE
    fi

    check_disk $JOB_CTRL 
    check_memory $JOB_CTRL
    #
    if [ "$DISK_STATUS" = "success" ] && [ "$MEMORY_STATUS" = "success" ]; then
        STATUS="success"
    elif [ "$DISK_STATUS" = "failed" ] || [ "$MEMORY_STATUS" = "failed" ]; then
        STATUS="failed"
    elif [ "$DISK_STATUS" = "inconclusive" ] || [ "$MEMORY_STATUS" = "inconclusive" ]; then
        STATUS="inconclusive"
    else
       STATUS="inconclusive"
    fi
    
    if [ "$JOB_CTRL" = "bg" ]; then
        print_status > $STATUS_FILE
    else
        print_status
    fi

    [ -f ${JOB_FILE} ] && /bin/rm ${JOB_FILE} 
    [ -f ${BG_JOB_FILE} ] && /bin/rm ${BG_JOB_FILE}
}
###############################################
initialize $ALL_ARGS

case "$ACTION" in
    bg-run)
           if is_job_running; then
               echo "json_output: {\"status\":\"success\",\"job\":\"${JOB}\"}"
           else
               ( ( run_job bg ) </dev/null &>/dev/null & ) && ( echo "json_output: {\"status\":\"success\",\"job\":\"${MYPID}\"}" && exit )
           fi
           rc=0
           ;;
    run)
           run_job
           rc=0
           ;;
    job-status)
           JOB=$JOBID
           show_job_status
           rc=0
           ;;
    *)
           usage
           rc=1
esac
exit $rc
