#!/bin/bash

WORK_DIR=/tmp/hw-diag
mem_diag_loc=https://git.vip.ebay.com/os-provisioning/hw-diag/raw/master/mem/mem-default.sh
mem_diag_script=/tmp/hw-diag/mem-default.sh
last_days=30    # check the last N days in ipmi logs
today_epoch=`date +%s`
last_sec=`expr $last_days \* 86400`
status=success
#########################################################
#
timeout 15 ipmitool sel elist > $WORK_DIR/ipmi_sel_before.log
if [ $? -ne 0 ]; then
   status=inconclusive
   message="ipmitool sel elist - command failed"
fi

#########################################################
# Memory stress tests
wget -q -O $mem_diag_script $mem_diag_loc
if [ -s $mem_diag_script ]; then
    chmod +x $mem_diag_script

    #sed -i 's/MemTotal/MemAvailable/' $mem_diag_script
    sed -i 's|SIZE=$(($MEMORY_KB / $CPU_COUNT))|SIZE=$((($MEMORY_KB - 4000000 ) / $CPU_COUNT))|' $mem_diag_script

    $mem_diag_script > $WORK_DIR/mem_diag.log 2>&1

    cat $WORK_DIR/mem_diag.log | grep "^FAILURE" > /dev/nul
    if [ $? -eq 0 ]; then
        status=failed
    fi
else
    echo "running different test" > /dev/null
fi

##########################################################
timeout 15 ipmitool sel elist > $WORK_DIR/ipmi_sel_after.log
if [ $? -ne 0 ]; then
   if [ $status != "failed" ]; then
       status=inconclusive
       message="ipmitool sel elist - command failed"
   fi
fi

##########################################################
# Don't really need this if search through the old messages
diff $WORK_DIR/ipmi_sel_before.log $WORK_DIR/ipmi_sel_after.log | grep -E "Memory.*Uncorrectable" > /dev/null
if [ $? -eq 0 ]; then
    status=failed
    message="Blah"
fi

##########################################################
# Get older messages
mem_errors=`cat $WORK_DIR/ipmi_sel_after.log | grep -E "Memory.*Uncorrectable" | tail -1`
if [[ ! -z $mem_errors ]]; then
    error_date=`echo $mem_errors | cut -d \| -f2 | sed -e 's/^[[:space:]]*//g' -e 's/[[:space:]]*\$//g'`
    if [[ ! -z $error_date ]]; then
        error_epoch=`date -d "$error_date" +"%s"`
        last_error_sec=`expr $today_epoch - $error_epoch`
        if [ $last_error_sec -lt $last_sec ]; then
            status=failed
            message="$mem_errors"
        fi
    fi
fi
#######################################################
if [ "$status" = "success" ]; then
    echo "status=$status"
    exit 0
else
    echo "status=$status"
    echo "failure_msg=$message"
    exit 1
fi
