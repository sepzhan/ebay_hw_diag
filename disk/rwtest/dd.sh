#!/bin/bash
DEV=$1
MODE=$2
parent_path=$( cd "$(dirname "${BASH_SOURCE[0]}")" ; pwd -P )

if [ "long" == "$MODE" ]; then
        FILE="${DEV//\//_}"
        rm -f "$parent_path/$FILE".long.status
        timeout 18000 dd if=/dev/zero of=$DEV bs=100M conv=fsync,noerror > "$parent_path/$FILE".long.log 2>&1
else
        FILE="${DEV//\//_}"
        rm -f "$parent_path/$FILE".status
        rm -f "$parent_path/$FILE".bak
        timeout 5 dd if=$DEV of="$parent_path/$FILE.bak" bs=440 count=1
        if [ $? -ne 0 ]; then
                echo fail > "$parent_path/$FILE".status
                exit 1
        fi
        timeout 5 dd if="$parent_path/$FILE.bak" of=$DEV conv=fsync
        if [ $? -ne 0 ]; then
                echo fail > "$parent_path/$FILE".status
                exit 1
        fi
        if echo $DEV | grep -iqF nvme; then
		dpkg --configure -a
                apt install -y fio
                speed=`timeout 20 fio --filename=$DEV --ioengine=libaio --numjobs=1 --size=2048m --rw=read --bs=128k --iodepth=256 --name=nvme --direct=1 |grep "READ: bw=" |sed 's/,.*//' |sed -E 's/.*?\((.+)M.*/\1/'`
		if [ "$speed" -gt "1200" ]; then
			echo "success(read speed is $speed MB/s)" > "$parent_path/$FILE".status
		else
			if [ -n "$speed" ]; then
				echo "fail(read speed $speed MB/s is too slow)" > "$parent_path/$FILE".status
			else
				echo "fail(read speed too slow)" > "$parent_path/$FILE".status
			fi
		fi
        else
                timeout 20 dd if=$DEV of=/dev/null bs=1M count=2048 iflag=direct
		if [ $? -eq 0 ]; then
			echo success > "$parent_path/$FILE".status
		else
			echo "fail(read speed too slow)" > "$parent_path/$FILE".status
		fi
        fi
        
fi
