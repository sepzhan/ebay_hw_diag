#!/bin/bash
COMMAND=$1
parent_path=$( cd "$(dirname "${BASH_SOURCE[0]}")" ; pwd -P )
name=`basename "$0"`
JOB_FILE="${parent_path}/${name}_runjobid"


function Run() {
        
	echo "execute work path is $parent_path" 
    
	ROOTDISK=$(ls /dev/mapper/isw* 2>/dev/null | head -n1);
	if [ -n "$ROOTDISK" ] && [ -b /dev/dm-0 ]; then
		ROOTDISK=/dev/dm-0;
	elif [ -b /dev/md126 ]; then
		ROOTDISK=/dev/md126; 	
	elif [ `cat /sys/devices/virtual/dmi/id/board_vendor` = "Newisys" ]; then
		ROOTDISK=/dev/sdd;	
	else
		if [ `lsblk -o name,type,size |grep disk|grep -v md |grep -v mapper |wc -l` -gt 3 ]; then
			ROOTDISK=/dev/`lsblk -o name,type,size |grep disk|grep -v md |grep -v mapper |sort -k3r -k1 | head -1 | awk '{print $1}'`;
		else
			ROOTDISK=/dev/`lsblk -o name,type,size |grep disk|grep -v md |grep -v mapper |sort -k3r -k1 | head -1 | awk '{print $1}'`;	
		fi		
	fi;
	
	echo "ROOTDISK is $ROOTDISK" 
	if [ -b "$ROOTDISK" ]; then
		umount "$ROOTDISK"?*
		echo "timeout 10 dd if=/dev/zero of=$ROOTDISK bs=2M count=1 conv=fsync"
		chmod +x "${parent_path}"/dd.sh
		timeout 10 "${parent_path}"/dd.sh "$ROOTDISK" 2M 1
		if [ $? -eq 0 ]; then		
			date
			echo "timeout 1800 dd if=/dev/zero of=$ROOTDISK bs=100M count=5000 conv=noerror,fsync"		
			timeout 1800 "${parent_path}"/dd.sh "$ROOTDISK" 100M 5000
			date
			sleep 60
			cat /proc/mdstat|grep "${ROOTDISK//\/dev\//}" |awk '{ print $1 }' | while read -r line ; do
			    echo "mdadm --stop /dev/$line"
			    mdadm --stop "/dev/$line"
			done

			parted --script --align optimal -- "$ROOTDISK" mklabel gpt
			parted --script --align optimal -- "$ROOTDISK" mkpart primary 1 2
			parted --script --align optimal -- "$ROOTDISK" name 1 bios_grub
			parted --script --align optimal -- "$ROOTDISK" set 1 bios_grub on
			parted --script --align optimal -- "$ROOTDISK" mkpart primary ext4 2 100%
			parted --script --align optimal -- "$ROOTDISK" name 2 boot
			parted --script --align optimal -- "$ROOTDISK" set 2 boot on
			mkfs.ext4 -F "$ROOTDISK"2
			mkdir /tmp/boot
			mount "$ROOTDISK"2 /tmp/boot
			grub-install --root-directory=/tmp/boot "$ROOTDISK"
			
			if [ $? -eq 0 ]; then
				echo "{\"bootorder_set\":\"true\"}"
				
				modelkey=D51PH-1ULH
				MODEL=`facter productname`
				if [[ "$MODEL" == *"$modelkey"* && ! -z `lspci | grep -i 'megaraid'` ]];then
					boot=$(echo "$ROOTDISK"| cut -d '/' -f 3 | sed -e 's/.*\(.\)$/\1/')
					all="abcdefghijklmnopqrstuvwxyz"
					x="${all%%$boot*}"
					virtnum=$([[ "$x" = "$all" ]] && echo -1 || echo "${#x}")
					#if [ $virtnum -ge 0 ]; then
						#echo "Setting virtual bootdrive on controller to $virtnum."
						#/usr/sbin/megacli -AdpBootDrive -set -L$virtnum -a0				
					#fi 
				fi
				
				#apt-get install -y screen
				#echo "start to clean other mbr"
				#lsblk -o name,type,size |grep disk|grep -v md |grep -v mapper |awk '{print $1}' | while read disk; do
				#	if [ "/dev/$disk" != "$ROOTDISK" ]; then
				#		screen -S "DDTEST_$disk" -d -m bash -c "timeout 5 dd if=/dev/zero of=/dev/$disk bs=440 count=1 conv=fsync"
				#	fi
				#done
				
			else
				echo "{\"bootorder_set\":\"false\"}"
			fi

		
		else
			echo "{\"bootorder_set\":\"false\",\"rootdisk_error\":\"$ROOTDISK dd failed\"}"
		fi
	else
		echo "{\"bootorder_set\":\"false\",\"rootdisk_error\":\"no root disk detected\"}"
	fi
  
  
}

function Check {  
  echo "check running status"
  runID=`pgrep -f "$name run"`
  JOB=`cat $JOB_FILE`
  STATUS_FILE="${parent_path}/${name}_jobstatus.${JOB}"
  
  if [ ! -z "$runID" ]; then
    echo "{\"status\":\"running\",\"jobid\":\"${JOB}\"}"
	exit
  fi
  
  if [ -f $STATUS_FILE ]; then
    result=`cat $STATUS_FILE`
    echo "{\"status\":\"completed\",\"jobid\":\"${JOB}\",\"result\":\"${result}\"}"
  else
	echo "{\"status\":\"not started\",\"jobid\":\"\"}"
  fi
  
}


case "$COMMAND" in
    check)
        Check
		exit
        ;;
    run)		
		runID=`pgrep -f "$name run"`			
		if (( $(grep -c . <<<"$runID") == 1 )); then				  		 
		  echo "removing old test result log..."  
		  rm -f "${parent_path}"/"${name}"_jobstatus.* 
		  rm -f "${parent_path}"/"${name}"_runjobid
		  rm -f "${parent_path}"/*.txt
		  echo "kicking off new run with id $runID..."
		  echo $runID > $JOB_FILE
		  STATUS_FILE="${parent_path}/${name}_jobstatus.${runID}"	
		  echo "log file is $STATUS_FILE"		  
          Run | tee $STATUS_FILE
		else
		  echo "a process is already running..."
		fi
		exit
        ;;    
    *)
        echo "[Failure]Invalid command $COMMAND"
        exit 5
        ;;
esac
