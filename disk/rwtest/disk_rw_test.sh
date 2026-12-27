#!/bin/bash
shopt -s lastpipe
mode=$1
if [ "long" != "$mode" ]; then	
	mode="short"
fi
echo "start to run disk read write test in $mode mode."
parent_path=$( cd "$(dirname "${BASH_SOURCE[0]}")" ; pwd -P )
chmod +x "$parent_path/dd.sh"

rm -f "$parent_path"/*.bak
rm -f "$parent_path"/*.status
rm -f "$parent_path"/*.log

apt-get -y  install screen

lsblk -o name,type,size |grep disk|grep -v md |grep -v mapper |awk '{print $1}' | while read disk; do
    echo "start to do short read/write test for /dev/$disk"
	bash -c "$parent_path/dd.sh /dev/$disk"
done
sleep 20
failure=""
allspeeds=""
lsblk -o name,type,size |grep disk|grep -v md |grep -v mapper |awk '{print $1}' | while read disk; do
    DEV="/dev/$disk"
	FILE="${DEV//\//_}.status"
	if [ -f "$parent_path/$FILE" ]; then
		result=$(cat "$parent_path/$FILE")
	else
		result="failed"
	fi

	rspeed=`echo "$result" |sed -E 's/.*\((.+)\).*/\1/'`
	result=`echo "$result" |sed 's/(.*//'`
	

	if [ "success" != "$result" ]; then
	    tag=`smartctl -a /dev/$disk |grep Number: |sed 's/ //g'|sed -z 's/\n/,/g'`
            tag=${tag::-1}
	    failure="$failure$disk($tag) read/write test $result $rspeed;"
	else
	    tag=`smartctl -a /dev/$disk |grep Number: |sed 's/ //g'|sed -z 's/\n/,/g'`
            tag=${tag::-1}
	    allspeeds="$allspeeds$disk($tag) read/write test $rspeed;"
	fi
done


if [ "long" == "$mode" ]; then	
	declare -A ddDiskArray
	lsblk -o name,type,size |grep disk|grep -v md |grep -v mapper |awk '{print $1}' | while read disk; do
		if [[ ${failure} != *"$disk"* ]];then
			echo "start to do dd whole disk for /dev/$disk"
			screen -S "DDTEST_$disk" -d -m bash -c "$parent_path/dd.sh /dev/$disk long"
			ddDiskArray["$disk"]=""
		fi		
	done
	
	x=1
	while [ $x -le 30 ]
	do
	  all_return=true
	  for d in "${!ddDiskArray[@]}"
	  do
		if [ -z "${ddDiskArray[$d]}" ]; then			
			all_return=false
		fi
	  done
	  if [ $all_return == true ]; then
		break
	  fi
	  echo "check result for the $x times"
	  for d in "${!ddDiskArray[@]}"
	  do		  
		if [ -z "${ddDiskArray[$d]}" ]; then
			FILE="_dev_$d.long.log"
			speed=""
			if [ -f "$parent_path/$FILE" ]; then
				speed=$(cat "$parent_path/$FILE" |grep "/s" |awk '{print $(NF-1),$NF}')
				if [ -n "$speed" ]; then
					ddDiskArray["$d"]=$speed
				fi
			fi
		fi
	  done
	  x=$(( $x + 1 ))
	  echo "sleep 10 minutes"
	  sleep 600
	done
	
	pkill dd
	speed_result=""
	for i in "${!ddDiskArray[@]}"
	do
		speed_result="$speed_result$i: ${ddDiskArray["$i"]}; "
	done
	echo "{\"disk read write test speed result\":\"$speed_result\"}"
fi

if [ -n "$failure" ]; then	
	echo "{\"disk read write test result\":\"$failure\"}"
else
	echo "{\"disk read write test result\":\"all disks passed\"}"
fi

if [ -n "$allspeeds" ]; then	
	echo "{\"disk read write test all passed speeds\":\"$allspeeds\"}"
fi
