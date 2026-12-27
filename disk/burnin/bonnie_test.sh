#!/bin/bash
# Commands: start status stop log check
COMMAND=$1
COVER=${2:-33}
# workaround to bypass remote execution issue
pattern=" |'"
if [[ $COMMAND =~ $pattern ]];then
    command_array=($COMMAND)
    COMMAND=${command_array[0]}
    COVER=${command_array[1]}
fi

USER_GROUP=root
CURRENT_TIME=`/bin/date "+%Y-%m-%d %H:%M:%S"`
TIMESTAMP=`/bin/date "+%s"`
LOG=bonnie.log
RAM_SIZE=`awk '/MemTotal:/ { printf "%d", $2/1024 }' /proc/meminfo`
DISKS=`lsblk -l | awk '/part/&&!/[SWAP]/ { print $1 }'`
DISK_ARRAY=($DISKS)
DISK_NUM=${#DISK_ARRAY[@]}
SCRIPTNAME=`basename $0`

function BonnieStart {
    pkill memtester
    # Set the log
    cp $LOG $LOG.$TIMESTAMP
    cat /dev/null > $LOG
    cp /var/log/kern.log /var/log/kern.log.$TIMESTAMP
    cat /dev/null > /var/log/kern.log
    cp /var/log/syslog /var/log/syslog.$TIMESTAMP
    cat /dev/null > /var/log/syslog

    echo "Num of disks is $DISK_NUM" >> $LOG
    echo "User group is $USER_GROUP" >> $LOG
    echo "Current time is $CURRENT_TIME" >> $LOG
    echo "Timestamp is $TIMESTAMP" >> $LOG

    # Install necessary packages
    apt-get install -y -qq bonnie++

    # Unmount all disks first
    # Unmount all possible mounted disks
    for path in `lsblk -l | awk '/part/&&!/[SWAP]/ { print $7 }'`
    do
        if [[ "$path" != "" ]];then
            umount $path > /dev/null 2>&1
        fi
    done

    # Mount all disks
    for disk in $DISKS
    do
        mkfs -t ext4 /dev/$disk > /dev/null 2>&1
        mkdir -p /tmp/$disk
        mount /dev/$disk /tmp/$disk
        if [[ $? -ne 0 ]];then
            echo "[Failure] Mount $disk fails." | tee -a $LOG
            BonnieClean
            exit 2
        fi
    done

    # Generate some processes for bonnie++
    /usr/sbin/bonnie++ -p $DISK_NUM -u $USER_GROUP >> $LOG 2>&1
    if [[ $? -ne 0 ]];then
        echo "[Failure] Fail to generate processes for bonnie++" | tee -a $LOG
        BonnieClean
        exit 3
    fi

    # Run bonnie++ process
    for i in $DISKS
    do
        # Get available size
        DISK_SIZE=`awk '/'$i'/ { printf "%d", $3/1024 }' /proc/partitions`
        FILE_SIZE=$(($DISK_SIZE * $COVER / 100))
        if [[ $FILE_SIZE -lt $(($RAM_SIZE * 2)) ]];then
            FILE_SIZE=$(($RAM_SIZE * 2))
        fi
        echo "Start test on /dev/$i with file size $FILE_SIZE" >> $LOG
        /usr/sbin/bonnie++ -y s -d /tmp/$i -m "$CURRENT_TIME" -s $FILE_SIZE -n 0 -u $USER_GROUP -f >> $LOG 2>&1  &
    done
}

function BonnieStatus {
    pgrep -f /usr/sbin/bonnie > /dev/null
    if [[ $? -ne 0 ]];then
        echo "Bonnie is not running"
    else
        echo "Bonnie is running"
    fi
}

function BonnieStop {
    pgrep -f /usr/sbin/bonnie > /dev/null
    if [[ $? -ne 0 ]];then
        echo "Bonnie is not running"
        exit 0
    fi

    pkill -f /usr/sbin/bonnie

    BonnieClean
    echo "Bonnie has been stopped"
}

function KillMemtester {
    pkill memtester
}

function BonnieClean {
    # Clean Bonnie generated files and unmount all disks
    for disk in $DISKS
    do
        rm -f /tmp/$disk/Bonnie.* &
        # umount /tmp/$disk > /dev/null 2>&1
    done
}

function BonnieLog {
    logs="/var/log/syslog /var/log/kern.log"
    if [[ "$1" == "all" ]];then
        logs="/var/log/syslog* /var/log/kern.log*"
    fi



        printf "\n\n***Disk error detected with following details:(no issue if empty)\n"
    # find disk errors
        printf "\n>>>disk issue in kernal log\n"
        BAD_SECTORS=`cat $logs | grep -Eo ", (\d*) Offline uncorrectable sectors" | cut -d ' ' -f 2`
        BAD_SECTORS2=`cat $logs | grep -Eo ", (\d*) Currently unreadable \(pending\) sectors" | cut -d ' ' -f 2`
    if [[ $BAD_SECTORS -ge 100 || $BAD_SECTORS2 -ge 100 ]];then
                cat $logs | grep kernel | egrep 'sd[a-m]|ata[0-9]' | egrep -i "error|failed|exception|invalid|corrupt|_err" | grep -v "failed to enable AA" | grep -v "ERST: Failed to get Error Log Address Range" | grep -vi "WRITE SAME" | egrep -v 'ansible-command|readahead-collector|kdump|ntpd'
    fi

        if [[ $BAD_SECTORS -ge 100 ]];then
        cat $logs | grep "Offline uncorrectable sectors"
        echo "HW Issue detected>> $BAD_SECTORS uncorrectable sectors detected"
    fi

        if [[ $BAD_SECTORS2 -ge 100 ]];then
                cat $logs | grep "Currently unreadable (pending) sectors"
        echo "HW Issue detected>> $BAD_SECTORS2 unreadable sectors detected"
    fi

        printf "\n\n***Memory error detected with following details:(no issue if empty)\n"
    # find memory errors
        ISSUE_NUMBER=`cat $logs | grep kernel | egrep 'CE error|mce:' | egrep -i "error|failed|exception|invalid|corrupt|_err" | grep -v "failed to enable AA" | grep -v "ERST: Failed to get Error Log Address Range" | grep -vi "WRITE SAME" | egrep -v 'ansible-command|readahead-collector|kdump|ntpd' |wc -l`
        if [[ $ISSUE_NUMBER -ge 1 ]];then
                cat $logs | grep kernel | egrep 'CE error|mce:' | egrep -i "error|failed|exception|invalid|corrupt|_err" | grep -v "failed to enable AA" | grep -v "ERST: Failed to get Error Log Address Range" | grep -vi "WRITE SAME" | egrep -v 'ansible-command|readahead-collector|kdump|ntpd'
                echo "HW Issue detected>> $ISSUE_NUMBER memory issue detected"
                printf "\n>>>mcelog info\n"
                tail -100 /var/log/mcelog
        fi

        printf "\n\n***All available drive info & health status details are show here\n"
        typecheck=$(hpssacli ctrl all show config)
        if [[ $? != 0 ]]; then
                printf ">>>drive info & health\n"
                arcconf getconfig 1 PD | grep -E "Device #|State\>|Serial number|Reported Location|Reported Channel|S.M.A.R.T. warnings" | grep -v Power
                /usr/sbin/megacli -pdlist -aall | egrep "Enclosure Device ID:|Slot Number:|Inquiry Data:|Error Count:|state|S.M.A.R.T."
                printf "\n>>>find serial # for hard drives\n"
                ls /dev/sd[a-z] /dev/sd[a-z][a-z] 2>/dev/null | awk -F\/ '{print $NF}' | while read drv; do smartctl -i /dev/$drv 2>&1>/dev/null; case $? in 2) serial=$(arcconf getconfig 1 al | grep $(ls -l /dev/disk/by-id | grep "$drv$" | rev | cut -d _ -f 1 | rev | awk '{print $1}') -A 16 | tail -1 | awk '{print $NF}'); SMART=$(arcconf getconfig 1 PD | grep -E "Device #|State\>|Serial number|Reported Location|Reported Channel|S.M.A.R.T. warnings" | grep -v Power | grep $serial -A 1 | tail -1 | awk '{print $NF}'); echo -n "Drive /dev/$drv Serial: $serial  S.M.A.R.T. Errors: $SMART"; echo -n " Errors: ";grep -i error /var/log/kern.log | grep "$drv," | wc -l; ;; 0) read serial SMART <<< $(smartctl -a /dev/$drv | grep -E "Serial Number|SMART overall" | awk '{print $NF}'); echo -n "Drive /dev/$drv Serial: $serial  S.M.A.R.T.: $SMART"; echo -n " Errors: ";grep -i error /var/log/kern.log | grep "$drv," | wc -l; ;; esac; done
                devices=( $(smartctl --scan | grep megaraid | awk '{print $3}') ); drives=( $(smartctl --scan | grep "/dev/sd" | awk '{print $1}') ); for ((i=0; i < ${#devices[@]}; ++i)); do serial=$(smartctl -a -d ${devices[$i]} ${drives[$i]} | grep -i "serial number:" | awk '{print $NF}'); result=$(smartctl -H -d ${devices[$i]} ${drives[$i]} | grep "SMART" | grep -v "===" | awk '{print $NF}'); echo -n "${drives[$i]} Serial: $serial SMART: $result"; j=$(echo ${drives[$i]} | cut -d/ -f3); echo -n " Errors: ";grep -i error /var/log/kern.log | grep "$j," | wc -l; done
        else
                printf ">>>drive info & health\n"
                hpssacli ctrl all show config detail
                printf "\n>>>find serial # for hard drives\n"
                hpssacli -help 2>&1 >/dev/null; if [[ $? == 0 ]]; then hpcmd=hpssacli; else hpcmd=hpacucli; fi; for i in $(ls /dev/sd[a-z] /dev/sd[a-z][a-z] 2>/dev/null); do read drive serial <<< $($hpcmd ctrl all show config detail | grep -i -B 19 -A 24 -E "$i" | grep -iE "Disk Name|Serial Number" | awk '{print $3}'); result=$(smartctl -H $i | grep "SMART" | grep -v "===" | awk '{print $NF}'); if [[ $drive ]]; then drivearray+=("$drive"); echo -n "Drive $drive Serial: $serial SMART: $result"; j=$(echo $i | cut -d/ -f3); echo -n " Errors: ";grep -i error /var/log/kern.log | grep "$j," | wc -l; fi; done; for i in $(ls /dev/sd[a-z] /dev/sd[a-z][a-z] 2>/dev/null); do if [[ " ${drivearray[*]} " != *" $i "* ]]; then serial=$(smartctl -a $i | grep -i "serial number:" | awk '{print $3}'); result=$(smartctl -H $i | grep "SMART" | grep -v "===" | awk '{print $NF}'); echo -n "Drive $i Serial: $serial SMART: $result"; j=$(echo $i | cut -d/ -f3); echo -n " Errors: ";grep -i error /var/log/kern.log | grep "$j," | wc -l;fi; done
        fi

}

function BonnieCheck {
    log=`BonnieLog $@ 2>&-`
    if [[ "$log" == *"HW Issue detected>>"* ]];then
                echo "Failure"
        echo "$log"
    else
        echo "Success"
    fi
}

case "$COMMAND" in
    start)
        BonnieStart
        ;;
    stop)
        BonnieStop
        ;;
    status)
        BonnieStatus
        ;;
    log)
        BonnieLog
        ;;
    check)
        BonnieCheck
        ;;
    check_all)
        BonnieCheck all
        ;;
    kill_memtester)
        KillMemtester
        ;;
    clean)
        BonnieClean
        ;;
    *)
        echo "[Failure]Invalid command $COMMAND"
        exit 5
        ;;
esac