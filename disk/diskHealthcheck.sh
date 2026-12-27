#!/bin/bash

vendor=`sudo /usr/sbin/dmidecode -s system-manufacturer | sed -n '$p'`
os=`cat /etc/issue | sed '/^$/d' | awk '{print $1}'`


diskError=false
failedDisk="Unidentified"
all_smarts=""
all_life_used=""
all_cw=""
all_tp=""
all_as=""
all_dur=""
all_duw=""
all_poh=""
all_us=""
all_mdie=""
all_eile=""
all_wctt=""
all_cctt=""


mega_check_result=""
hp_controller_info=""
adpt_check_result=""
hw_check_result=""

#smart
hp_smart_check_result=""
mega_smart_check_result=""
adaptec_smart_check_result=""
hw_validation_version="0.1"

error_summary=""
url="https://reparo.stratus.ebay.com/reparo/v2/heatmap/reportdiskmetrics"
servername=`hostname -f`

PATH=/bin:/usr/bin:/usr/sbin:/usr/local/bin:/sbin

export PATH

function removeLock(){
    if [[ -s /tmp/diskHealthChecklock.log ]];then
        rm -rf /tmp/diskHealthChecklock.log
    fi
}

function smartctl_env_config(){
   smartctl_cmd=`which smartctl 2>/dev/null`
   if [[ -z $smartctl_cmd ]];then
       removeLock
       exit 0
   fi

}
 
function megacli_install(){
    megacli_cmd=`which megacli 2>/dev/null`
    if [[ -z $megacli_cmd ]];then
        megacli_cmd="/opt/MegaRAID/MegaCli/MegaCli64"
    fi
    if [[ -x $megacli_cmd ]];then
        echo "mega command exist" >/dev/null
    else
        removeLock
        exit 0
    fi
    

}

function arcconf_install(){

    arcconf_cmd=`which arcconf 2>/dev/null`
    if [[ -z $arcconf_cmd ]];then
        removeLock
        exit 0
    fi
    
    
}

function hpssacli_install(){
    hpssacli_cmd=`which hpssacli 2>/dev/null`
    if [[ -z $hpssacli_cmd ]];then
        hpssacli_cmd=`which hpacucli 2>/dev/null`
    fi
    if [[ -z $hpssacli_cmd ]];then
        removeLock
        exit 0
    fi

}

function update_failed_disk(){
    deviceName=$1
    deviceModel=$2
    deviceSerial=$3

    deviceModel="$(sed -e 's/^[[:space:]]*//g' -e 's/[[:space:]]*\$//g' <<<$deviceModel)"
    deviceSerial="$(sed -e 's/^[[:space:]]*//g' -e 's/[[:space:]]*\$//g' <<<$deviceSerial)"

    newFailedDisk="Device: $deviceName, Model: $deviceModel, SerialNumber: $deviceSerial"

    if [ "$failedDisk" = "Unidentified" ]; then
        failedDisk=$newFailedDisk
    else
        if [[ ! $failedDisk =~ $newFailedDisk ]]; then
            failedDisk="$failedDisk; $newFailedDisk"
        fi
    fi
}


function smart_short_test(){
    test_error=`sudo $smartctl_cmd -t short $* | grep -E 'scsi error badly|scsi error aborted'`
    if [[ ! -z $test_error ]];then
       serial_num=`sudo $smartctl_cmd -i $* | grep -i 'Serial Number:' | cut -d ':' -f2 | sed 's/ //g' `
       #device_model=`sudo $smartctl_cmd -i $* | grep -E 'Product|Device Model' | cut -d ':' -f 2 | sed 's/ //g' | tr '\n' ' '`
       device_model=`sudo $smartctl_cmd -i $* | grep -E 'Device Model' | cut -d ':' -f 2 | sed 's/ //g' | tr '\n' ' '`
       diskError=true
       if [[ -z $error_summary ]];then
        error_summary="{\"command\":\"sudo $smartctl_cmd -i $*\",\"error\":\"smart short test error : $test_error\",\"disk\":{\"serialNum\":\"$serial_num\",\"model\":\"$device_model\"}}"
       else
        error_summary="$error_summary,{\"command\":\"sudo $smartctl_cmd -i $*\",\"error\":\"smart short test error : $test_error\",\"disk\":{\"serialNum\":\"$serial_num\",\"model\":\"$device_model\"}}"
       fi
       # error_summary="command $smartctl_cmd -t short $*, errordiskInfo:$serial_num Model:$device_model; smart error: $test_error & $error_summary "
       #
       deviceName=$1
       [ -z "$serial_num" ] && serial_num="n/a"
       [ -z "$device_model" ] && device_model="n/a"
       update_failed_disk $deviceName $device_model $serial_num
    else
       smart_all_status_check $*
    fi
}

function smart_all_status_check() {    
	isRota=`lsblk -d -o name,rota $* | awk 'NR==2 {print $2}' | xargs`
    
	Reallocated_Sector_Ct=`smartctl -a $* | grep 'Reallocated_Sector_Ct' | sed 's/(.*)//g' | awk '{print $NF}' | sed 's/ //g'`	
	if [[ ( $Reallocated_Sector_Ct -gt 5 && "$isRota" == "1" ) || $Reallocated_Sector_Ct -gt 128 ]];then
		diskError=true
		if $diskError;then
			errmsg="attribute 'Reallocated_Sector_Ct' > 5 for HDD or > 128 for SSD"
			serial_num=`sudo $smartctl_cmd -i $* | grep -i 'Serial Number:' | cut -d ':' -f2 | sed 's/ //g' `
			device_model=`sudo $smartctl_cmd -i $* | grep -E 'Device Model' | cut -d ':' -f 2 | sed 's/ //g' | tr '\n' ' '`
			if [[ -z $error_summary ]];then
				error_summary="{\"command\":\"$smartctl_cmd  -a $* | grep 'Reallocated_Sector_Ct'\",\"error\":\"smart occurred error : $errmsg\",\"disk\":{\"serialNum\":\"$serial_num\",\"model\":\"$device_model\"}}"
			else
				error_summary="$error_summary,{\"command\":\"$smartctl_cmd  -a $* | grep 'Reallocated_Sector_Ct'\",\"error\":\"smart occurred error : $errmsg\",\"disk\":{\"serialNum\":\"$serial_num\",\"model\":\"$device_model\"}}"

			fi
			deviceName=$*
			[ -z "$serial_num" ] && serial_num="n/a"
			[ -z "$device_model" ] && device_model="n/a"
			update_failed_disk $deviceName $device_model $serial_num  
		fi
	fi


    Spin_Retry_Count=`smartctl -a $* | grep 'Spin_Retry_Count' | sed 's/(.*)//g' | awk '{print $NF}' | sed 's/ //g'`                
    if [[ $Spin_Retry_Count -gt 5 && "$isRota" == "1" ]];then
        diskError=true
        if $diskError;then
            errmsg="attribute 'Spin_Retry_Count' > 5 for HDD"
            serial_num=`sudo $smartctl_cmd -i $* | grep -i 'Serial Number:' | cut -d ':' -f2 | sed 's/ //g' `
            device_model=`sudo $smartctl_cmd -i $* | grep -E 'Device Model' | cut -d ':' -f 2 | sed 's/ //g' | tr '\n' ' '`
            if [[ -z $error_summary ]];then
                error_summary="{\"command\":\"$smartctl_cmd  -a $* | grep 'Spin_Retry_Count'\",\"error\":\"smart occurred error : $errmsg\",\"disk\":{\"serialNum\":\"$serial_num\",\"model\":\"$device_model\"}}"
            else
                error_summary="$error_summary,{\"command\":\"$smartctl_cmd  -a $* | grep 'Spin_Retry_Count'\",\"error\":\"smart occurred error : $errmsg\",\"disk\":{\"serialNum\":\"$serial_num\",\"model\":\"$device_model\"}}"

            fi
            deviceName=$*
            [ -z "$serial_num" ] && serial_num="n/a"
            [ -z "$device_model" ] && device_model="n/a"
            update_failed_disk $deviceName $device_model $serial_num  
        fi
    fi

    Current_Pending_Sector=`smartctl -a $* | grep 'Current_Pending_Sector' | sed 's/(.*)//g' | awk '{print $NF}' | sed 's/ //g'`                
    if [[ $Current_Pending_Sector -gt 0 && "$isRota" == "1" ]];then
        diskError=true
        if $diskError;then
            errmsg="attribute 'Current_Pending_Sector' > 0 for HDD"
            serial_num=`sudo $smartctl_cmd -i $* | grep -i 'Serial Number:' | cut -d ':' -f2 | sed 's/ //g' `
            device_model=`sudo $smartctl_cmd -i $* | grep -E 'Device Model' | cut -d ':' -f 2 | sed 's/ //g' | tr '\n' ' '`
            if [[ -z $error_summary ]];then
                error_summary="{\"command\":\"$smartctl_cmd  -a $* | grep 'Current_Pending_Sector'\",\"error\":\"smart occurred error : $errmsg\",\"disk\":{\"serialNum\":\"$serial_num\",\"model\":\"$device_model\"}}"
            else
                error_summary="$error_summary,{\"command\":\"$smartctl_cmd  -a $* | grep 'Current_Pending_Sector'\",\"error\":\"smart occurred error : $errmsg\",\"disk\":{\"serialNum\":\"$serial_num\",\"model\":\"$device_model\"}}"

            fi
            deviceName=$*
            [ -z "$serial_num" ] && serial_num="n/a"
            [ -z "$device_model" ] && device_model="n/a"
            update_failed_disk $deviceName $device_model $serial_num  
        fi
    fi

    Offline_Uncorrectable=`smartctl -a $* | grep 'Offline_Uncorrectable' | sed 's/(.*)//g' | awk '{print $NF}' | sed 's/ //g'`                
    if [[ $Offline_Uncorrectable -gt 0 && "$isRota" == "1" ]];then
        diskError=true
        if $diskError;then
            errmsg="attribute 'Offline_Uncorrectable' > 0 for HDD"
            serial_num=`sudo $smartctl_cmd -i $* | grep -i 'Serial Number:' | cut -d ':' -f2 | sed 's/ //g' `
            device_model=`sudo $smartctl_cmd -i $* | grep -E 'Device Model' | cut -d ':' -f 2 | sed 's/ //g' | tr '\n' ' '`
            if [[ -z $error_summary ]];then
                error_summary="{\"command\":\"$smartctl_cmd  -a $* | grep 'Offline_Uncorrectable'\",\"error\":\"smart occurred error : $errmsg\",\"disk\":{\"serialNum\":\"$serial_num\",\"model\":\"$device_model\"}}"
            else
                error_summary="$error_summary,{\"command\":\"$smartctl_cmd  -a $* | grep 'Offline_Uncorrectable'\",\"error\":\"smart occurred error : $errmsg\",\"disk\":{\"serialNum\":\"$serial_num\",\"model\":\"$device_model\"}}"

            fi
            deviceName=$*
            [ -z "$serial_num" ] && serial_num="n/a"
            [ -z "$device_model" ] && device_model="n/a"
            update_failed_disk $deviceName $device_model $serial_num  
        fi
    fi
		
	Command_Timeout=`smartctl -a $* | grep 'Command_Timeout' | sed 's/(.*)//g' | awk '{print $NF}' | sed 's/ //g'`  
    Command_Timeout=`printf "%x" $Command_Timeout | rev |cut -c -4| rev`
    Command_Timeout=`printf "%d" 0x$Command_Timeout`
	if [[ $Command_Timeout -ge 1000 ]];then
		diskError=true
		if $diskError;then
			errmsg="attribute 'Command_Timeout' >= 1000"
			serial_num=`sudo $smartctl_cmd -i $* | grep -i 'Serial Number:' | cut -d ':' -f2 | sed 's/ //g' `
			device_model=`sudo $smartctl_cmd -i $* | grep -E 'Device Model' | cut -d ':' -f 2 | sed 's/ //g' | tr '\n' ' '`
			if [[ -z $error_summary ]];then
				error_summary="{\"command\":\"$smartctl_cmd  -a $* | grep 'Command_Timeout'\",\"error\":\"smart occurred error : $errmsg\",\"disk\":{\"serialNum\":\"$serial_num\",\"model\":\"$device_model\"}}"
			else
				error_summary="$error_summary,{\"command\":\"$smartctl_cmd  -a $* | grep 'Command_Timeout'\",\"error\":\"smart occurred error : $errmsg\",\"disk\":{\"serialNum\":\"$serial_num\",\"model\":\"$device_model\"}}"

			fi
			deviceName=$*
			[ -z "$serial_num" ] && serial_num="n/a"
			[ -z "$device_model" ] && device_model="n/a"
			update_failed_disk $deviceName $device_model $serial_num  
		fi
	fi
}


function smart_check(){

    if [[ -z `lspci | grep -i 'raid' | sed '/^$/d'` ]];then
        #for device in `lsblk -d -nl -o name | sed 's/ //g'`;do
        for device in `lsblk -d -nl -o name,type | grep disk | awk '{print $1}'`;do
            smart_short_test /dev/$device
        done

        sleep 130s
        
        #for device in `lsblk -d -nl -o name | sed 's/ //g'`;do
        for device in `lsblk -d -nl -o name,type | grep disk | awk '{print $1}'`;do
            
            inValidDevice=`echo "$device" | grep -E '[0-9]{1,}'|grep -v 'nvme'`
            
            if [[ ! -z $inValidDevice ]];then
                #echo "invalidDiskDevice"
                continue
            fi

            #overall_health=`sudo $smartctl_cmd  -q errorsonly -H -A -l selftest /dev/$device | sed '/^$/d' | tr -d '\n'`
            overall_health=`sudo $smartctl_cmd  -q errorsonly -a -A -l selftest /dev/$device | grep -v 'ID# ATTRIBUTE_NAME' | grep -v 'Airflow_Temperature_Cel' | grep -v 'device lacks SMART capability' | grep -v -E 'Error [0-9]+ occurred at disk power-on' | grep -v -i 'ATA Error Count' | sed '/^$/d' | tr -d '\n'`
            device_model=`sudo $smartctl_cmd -i /dev/$device | grep -i 'Device Model:' | cut -d ':' -f2 | sed 's/ //g' | tr '\n' ' '`
            if [[ -z $device_model ]];then				
                device_model=`sudo $smartctl_cmd -i /dev/$device | grep -i 'Model Number:' | cut -d ':' -f2 | sed 's/ //g' | tr '\n' ' '`
            fi
            serial_num=`sudo $smartctl_cmd -i /dev/$device | grep -i 'Serial Number:' | cut -d ':' -f2 | sed 's/ //g'`
            percentage_used=`sudo $smartctl_cmd -a /dev/$device | grep -i 'Percentage Used:' | cut -d ':' -f2 | sed 's/ //g'| sed 's/%//g'`
			cw=`sudo $smartctl_cmd -a /dev/$device | grep -i 'Critical Warning:' | cut -d ':' -f2 | sed 's/ //g'| sed 's/%//g'`
			tp=`sudo $smartctl_cmd -a /dev/$device | grep -i 'Temperature:' | cut -d ':' -f2 | sed 's/ //g'| sed 's/%//g'`
			as=`sudo $smartctl_cmd -a /dev/$device | grep -i 'Available Spare:' | cut -d ':' -f2 | sed 's/ //g'| sed 's/%//g'`
			dur=`sudo $smartctl_cmd -a /dev/$device | grep -i 'Data Units Read:' | cut -d ':' -f2 | sed 's/ //g'| sed 's/%//g'`
			duw=`sudo $smartctl_cmd -a /dev/$device | grep -i 'Data Units Written:' | cut -d ':' -f2 | sed 's/ //g'| sed 's/%//g'`
			poh=`sudo $smartctl_cmd -a /dev/$device | grep -i 'Power On Hours:' | cut -d ':' -f2 | sed 's/ //g'| sed 's/%//g'`
			us=`sudo $smartctl_cmd -a /dev/$device | grep -i 'Unsafe Shutdowns:' | cut -d ':' -f2 | sed 's/ //g'| sed 's/%//g'`
			mdie=`sudo $smartctl_cmd -a /dev/$device | grep -i 'Media and Data Integrity Errors:' | cut -d ':' -f2 | sed 's/ //g'| sed 's/%//g'`
			eile=`sudo $smartctl_cmd -a /dev/$device | grep -i 'Error Information Log Entries:' | cut -d ':' -f2 | sed 's/ //g'| sed 's/%//g'`
			wctt=`sudo $smartctl_cmd -a /dev/$device | grep -i 'Warning  Comp. Temperature Time:' | cut -d ':' -f2 | sed 's/ //g'| sed 's/%//g'`
			cctt=`sudo $smartctl_cmd -a /dev/$device | grep -i 'Critical Comp. Temperature Time:' | cut -d ':' -f2 | sed 's/ //g'| sed 's/%//g'`
            if [[ -z $percentage_used ]];then
                percentage_used="n/a"
            fi
			if [[ -z $cw ]];then
                cw="n/a"
            fi
			if [[ -z $tp ]];then
                tp="n/a"
            fi
			if [[ -z $as ]];then
                as="n/a"
            fi
			if [[ -z $dur ]];then
                dur="n/a"
            fi
			if [[ -z $duw ]];then
                duw="n/a"
            fi
			if [[ -z $poh ]];then
                poh="n/a"
            fi
			if [[ -z $us ]];then
                us="n/a"
            fi
			if [[ -z $mdie ]];then
                mdie="n/a"
            fi
			if [[ -z $eile ]];then
                eile="n/a"
            fi
			if [[ -z $wctt ]];then
                wctt="n/a"
            fi
			if [[ -z $cctt ]];then
                cctt="n/a"
            fi

            if [[ ! -z $overall_health ]];then
                diskError=true
                overall_health="${overall_health::150}..."
                # error_summary="command: $smartctl_cmd  -q errorsonly -a -H -A -l selftest /dev/$device, errordiskInfo:$serial_num Model:$device_model $device;smart error:$overall_health & $error_summary"
                if [[ -z $error_summary ]];then
                    error_summary="{\"command\":\"$smartctl_cmd  -q errorsonly -a -H -A -l selftest /dev/$device\",\"error\":\"smart overall status error : $overall_health\",\"disk\":{\"serialNum\":\"$serial_num\",\"model\":\"$device_model\"}}"
                else
                    error_summary="$error_summary,{\"command\":\"$smartctl_cmd  -q errorsonly -a -H -A -l selftest /dev/$device\",\"error\":\"smart overall status error : $overall_health\",\"disk\":{\"serialNum\":\"$serial_num\",\"model\":\"$device_model\"}}"
                fi
                [ -z "$serial_num" ] && serial_num="n/a"
                [ -z "$device_model" ] && device_model="n/a"
                 update_failed_disk "/dev/$device" "$device_model" "$serial_num"
            else
				overall_health=`sudo $smartctl_cmd  -H /dev/$device | grep -i "test result" | grep -i -E 'FAILED'`						
				if [[ ! -z $overall_health ]];then
					diskError=true
					overall_health="${overall_health::150}..."
					# error_summary="command: $smartctl_cmd  -q errorsonly -a -H -A -l selftest /dev/$device, errordiskInfo:$serial_num Model:$device_model $device;smart error:$overall_health & $error_summary"
					if [[ -z $error_summary ]];then
						error_summary="{\"command\":\"$smartctl_cmd -H /dev/$device\",\"error\":\"smart overall status error : $overall_health\",\"disk\":{\"serialNum\":\"$serial_num\",\"model\":\"$device_model\"}}"
					else
						error_summary="$error_summary,{\"command\":\"$smartctl_cmd -H /dev/$device\",\"error\":\"smart overall status error : $overall_health\",\"disk\":{\"serialNum\":\"$serial_num\",\"model\":\"$device_model\"}}"
					fi
					[ -z "$serial_num" ] && serial_num="n/a"
					[ -z "$device_model" ] && device_model="n/a"
					 update_failed_disk "/dev/$device" "$device_model" "$serial_num"
				fi
            fi
            s_health=`sudo $smartctl_cmd  -H /dev/$device | grep -i -E 'passed|ok'`
            if [[ -z $overall_health ]];then
                overall_health=$s_health
            fi

            #echo "collect smart raw data $device"
            if [[ ! -z `sudo $smartctl_cmd -A /dev/$device | grep -i "Vendor Specific SMART Attributes with Thresholds"` ]];then
                sudo $smartctl_cmd -A /dev/$device | sed '/^$/d' | sed -n '7,$p' > /tmp/smartRaw$device.log
                while read rawline;do
                    echo $rawline | awk '{print $1,$2,$3,$4,$5,$6,$7,$8,$9,$10}' | while read ID ATTRIBUTE_NAME FLAG VALUE WORST THRESH TYPE UPDATED WHEN_FAILED RAW_VALUE;do
                        echo "{\"ID\":\"$ID\",\"ATTRIBUTE_NAME\":\"$ATTRIBUTE_NAME\",\"FLAG\":\"$FLAG\",\"VALUE\":\"$VALUE\",\"WORST\":\"$WORST\",\"THRESH\":\"$THRESH\",\"TYPE\":\"$TYPE\",\"UPDATED\":\"$UPDATED\",\"WHEN_FAILED\":\"$WHEN_FAILED\",\"RAW_VALUE\":\"$RAW_VALUE\"}" >> /tmp/smartRaw$device.json                 
                    done 

                done < /tmp/smartRaw$device.log
                smart_info=""
                while read jsonline;do
                    if [[  -z `echo $jsonline | grep -i 'ID#'` ]] && [[  -z `echo $jsonline | grep -i 'Unknown_Attribute'` ]];then
                        if [[ -z $smart_info ]];then
                            smart_info="$jsonline"
                        else
                            smart_info="$smart_info,$jsonline"
                        fi
                        
                    fi
                done < /tmp/smartRaw$device.json

                rm -rf /tmp/smartRaw$device.log
                rm -rf /tmp/smartRaw$device.json
            fi

            if [[ -z $all_smarts ]];then
                all_smarts="{\"disk\":\"/dev/$device\",\"status\":\"$overall_health\",\"Device Model\":\"$device_model\",\"Serial Number\":\"$serial_num\",\"attributes\":[$smart_info]}"
            else
                all_smarts="$all_smarts,{\"disk\":\"/dev/$device\",\"status\":\"$overall_health\",\"Device Model\":\"$device_model\",\"Serial Number\":\"$serial_num\",\"attributes\":[$smart_info]}"
            fi


            if [[ -z $all_life_used ]];then
                all_life_used="{\"disk\":\"/dev/$device\",\"percentage used\":\"$percentage_used\"}"
            else
                all_life_used="$all_life_used,{\"disk\":\"/dev/$device\",\"percentage used\":\"$percentage_used\"}"
            fi
			
			if [[ -z $all_cw ]];then
                all_cw="{\"disk\":\"/dev/$device\",\"Critical Warning\":\"$cw\"}"
            else
                all_cw="$all_cw,{\"disk\":\"/dev/$device\",\"Critical Warning\":\"$cw\"}"
            fi
			
			if [[ -z $all_tp ]];then
                all_tp="{\"disk\":\"/dev/$device\",\"Temperature\":\"$tp\"}"
            else
                all_tp="$all_tp,{\"disk\":\"/dev/$device\",\"Temperature\":\"$tp\"}"
            fi
			
			if [[ -z $all_as ]];then
                all_as="{\"disk\":\"/dev/$device\",\"Available Spare\":\"$as\"}"
            else
                all_as="$all_as,{\"disk\":\"/dev/$device\",\"Available Spare\":\"$as\"}"
            fi
			
			if [[ -z $all_dur ]];then
                all_dur="{\"disk\":\"/dev/$device\",\"Data Units Read\":\"$dur\"}"
            else
                all_dur="$all_dur,{\"disk\":\"/dev/$device\",\"Data Units Read\":\"$dur\"}"
            fi
			
			if [[ -z $all_duw ]];then
                all_duw="{\"disk\":\"/dev/$device\",\"Data Units Written\":\"$duw\"}"
            else
                all_duw="$all_duw,{\"disk\":\"/dev/$device\",\"Data Units Written\":\"$duw\"}"
            fi
			
			if [[ -z $all_poh ]];then
                all_poh="{\"disk\":\"/dev/$device\",\"Power On Hours\":\"$poh\"}"
            else
                all_poh="$all_poh,{\"disk\":\"/dev/$device\",\"Power On Hours\":\"$poh\"}"
            fi
			
			if [[ -z $all_us ]];then
                all_us="{\"disk\":\"/dev/$device\",\"Unsafe Shutdowns\":\"$us\"}"
            else
                all_us="$all_us,{\"disk\":\"/dev/$device\",\"Unsafe Shutdowns\":\"$us\"}"
            fi
			
			if [[ -z $all_mdie ]];then
                all_mdie="{\"disk\":\"/dev/$device\",\"Media and Data Integrity Errors\":\"$mdie\"}"
            else
                all_mdie="$all_mdie,{\"disk\":\"/dev/$device\",\"Media and Data Integrity Errors\":\"$mdie\"}"
            fi
			
			if [[ -z $all_eile ]];then
                all_eile="{\"disk\":\"/dev/$device\",\"Error Information Log Entries\":\"$eile\"}"
            else
                all_eile="$all_eile,{\"disk\":\"/dev/$device\",\"Error Information Log Entries\":\"$eile\"}"
            fi
			
			if [[ -z $all_wctt ]];then
                all_wctt="{\"disk\":\"/dev/$device\",\"Warning  Comp Temperature Time\":\"$wctt\"}"
            else
                all_wctt="$all_wctt,{\"disk\":\"/dev/$device\",\"Warning  Comp Temperature Time\":\"$wctt\"}"
            fi
			
			if [[ -z $all_cctt ]];then
                all_cctt="{\"disk\":\"/dev/$device\",\"Critical Comp Temperature Time\":\"$cctt\"}"
            else
                all_cctt="$all_cctt,{\"disk\":\"/dev/$device\",\"Critical Comp Temperature Time\":\"$cctt\"}"
            fi
        done

        all_smarts="\"smart check result\":[$all_smarts],\"life_used\":[$all_life_used],\"cw\":[$all_cw],\"tp\":[$all_tp],\"as\":[$all_as],\"dur\":[$all_dur],\"duw\":[$all_duw],\"poh\":[$all_poh],\"us\":[$all_us],\"mdie\":[$all_mdie],\"eile\":[$all_eile],\"wctt\":[$all_wctt],\"cctt\":[$all_cctt],\"disk_error\":$diskError,\"desc\":\"S.M.A.R.T check\""
  
        all_smarts="{$all_smarts}"
        #echo $all_smarts
    fi
    
}


function hp_raid_check(){

    if [[ $vendor =~ [H|h][P|p] ]];then
        if [[ ! -z `lspci | grep -i 'raid'` ]];then

            hpssacli_install
            controller_name=`sudo $hpssacli_cmd ctrl all show config | sed '/^$/d'| head -n 1 | awk '{print $1,$2,$3}'`
            controller_status=`sudo $hpssacli_cmd ctrl all show status  | grep -i 'Controller Status' | cut -d':' -f2`

            slot_num=`sudo $hpssacli_cmd ctrl all show  | awk '/Slot/ {print $6}'`
            sudo $hpssacli_cmd ctrl slot=$slot_num pd all show status | sed '/^$/d'  > /tmp/hpsPhy.log
            if [[ -s /tmp/hpsPhy.log ]];then
                while read line; do
                    disk_name=`echo $line | awk -F '(' '{print $1}' | sed 's/[ \t]*$//g' | sed 's/^[ \t]*//g'`
                    status=`echo $line | awk -F ':' '{print $NF}' | sed 's/ //g'`
                    disk_location=`echo $disk_name |  awk '{print $NF}'`
                    disk_bay=`echo $disk_location | awk -F ':' '{print $NF}'`


                    sudo $hpssacli_cmd ctrl slot=$slot_num pd $disk_location show detail > /tmp/hpsPhy_$disk_bay
                    disk_serial_num=`less /tmp/hpsPhy_$disk_bay | grep 'Serial Number' | cut -d':' -f2 | sed 's/ //g'`
                    #disk_vendor=`less /tmp/hpsPhy_$disk_bay | grep 'Model' | cut -d ':' -f2 | awk '{print $1}'`
                    disk_model=`less /tmp/hpsPhy_$disk_bay | grep 'Model' | cut -d ':' -f2 | sed 's/^[ \t]*//g'`
                    disk_interface_type=`less /tmp/hpsPhy_$disk_bay | grep 'Interface Type' | cut -d ':' -f2 | sed 's/ //g' `

                    if [[ $status  != "OK" ]];then
                        diskError=true
                        # error_summary="command: $hpssacli_cmd ctrl slot=$slot_num pd all show status errordiskInfo:$disk_serial_num Model:$disk_model , $disk_name:$status & $error_summary"
                        if [[ -z $error_summary ]];then
                            error_summary="{\"command\":\"$hpssacli_cmd ctrl slot=$slot_num pd all show status\",\"error\":\"raid status error : status in raid of disk $disk_name is $status\",\"disk\":{\"serialNum\":\"$disk_serial_num\",\"model\":\"$disk_model\",\"extraInfo\":\"$disk_location\"}}"
                        else
                            error_summary="$error_summary,{\"command\":\"$hpssacli_cmd ctrl slot=$slot_num pd all show status\",\"error\":\"raid status error : status in raid of disk $disk_name is $status\",\"disk\":{\"serialNum\":\"$disk_serial_num\",\"model\":\"$disk_model\",\"extraInfo\":\"$disk_location\"}}"
                        fi
                        [ -z "$disk_serial_num" ] && disk_serial_num="n/a"
                        [ -z "$disk_model" ] && disk_model="n/a" 
                        #HERE
                        update_failed_disk "$disk_name" "$disk_model" "$disk_serial_num"
                    fi
                    if [[ -z $physicaldisk_info ]];then
                         physicaldisk_info="{\"disk\":\"$disk_name\",\"status\":\"$status\",\"Serial Number\":\"$disk_serial_num\",\"inquery_data\":\"$disk_model\",\"Interface Type\":\"$disk_interface_type\"}"
                    else
                         physicaldisk_info="{\"disk\":\"$disk_name\",\"status\":\"$status\",\"Serial Number\":\"$disk_serial_num\",\"inquery_data\":\"$disk_model\",\"Interface Type\":\"$disk_interface_type\"},$physicaldisk_info"
                    fi
                    rm -rf /tmp/hpsPhy_$disk_bay
                done < /tmp/hpsPhy.log
                
                if [[ ! -z $physicaldisk_info ]];then
                         physicaldisk_info="\"physical disk status\":[$physicaldisk_info]"
                fi

            else
                diskError=true
            fi

            sudo $hpssacli_cmd ctrl slot=$slot_num ld  all show status | sed '/^$/d' > /tmp/hpsLg.log
            if [[ -s /tmp/hpsLg.log  ]];then
                while read line; do
                    ldisk="`echo $line | awk -F '(' '{print $1}' | sed 's/[ \t]*$//g'`"
                    lstatus=`echo $line | awk -F ':' '{print $NF}' | sed 's/ //g'`
                    lraid_config=`echo $line | grep -o '(.*)' | awk -F ',' '{print $NF}' | sed 's/ //g' | tr -d ')'`
                    if [[ $lstatus != "OK" ]];then
                        diskError=true
                        # error_summary="command: $hpssacli_cmd ctrl slot=$slot_num ld  all show status, errordiskInfo:$ldisk $lstatus & $error_summary "
                        if [[ -z $error_summary ]];then
                            error_summary="{\"command\":\"$hpssacli_cmd ctrl slot=$slot_num ld  all show status\",\"error\":\"raid status error : status in raid of $ldisk is $lstatus\",\"disk\":{\"serialNum\":\"$ldisk\",\"model\":\"na\"}}"
                        else
                            error_summary="$error_summary,{\"command\":\"$hpssacli_cmd ctrl slot=$slot_num ld  all show status\",\"error\":\"raid status error : status in raid of $ldisk is $lstatus\",\"disk\":{\"serialNum\":\"$ldisk\",\"model\":\"na\"}}"

                        fi
                        #TODO
                        update_failed_disk "$ldisk" unknown unknown
                    fi
                    if [[ -z $logicaldisk_info ]];then
                       logicaldisk_info="{\"disk\":\"$ldisk\",\"status\":\"$lstatus\",\"RAID Level\":\"$lraid_config\"}"
                    else
                       logicaldisk_info="{\"disk\":\"$ldisk\",\"status\":\"$lstatus\",\"RAID Level\":\"$lraid_config\"},$logicaldisk_info"
                    fi

                done < /tmp/hpsLg.log

                if [[ ! -z $logicaldisk_info ]];then
                        logicaldisk_info="\"logical disk status\":[$logicaldisk_info]"
                fi

            else
                diskError=true
            fi
            hp_raid_check_result="\"controller\":\"$controller_name\",\"controller_status\":\"$controller_status\""
         
            if [[ ! -z $physicaldisk_info ]];then

                hp_raid_check_result="$hp_raid_check_result,$physicaldisk_info"

            fi
            if [[ ! -z $logicaldisk_info ]];then
                hp_raid_check_result="$hp_raid_check_result,$logicaldisk_info"
            fi
            if [[ ! -z $hp_raid_check_result ]];then
                  hp_raid_check_result="{$hp_raid_check_result}"
                  hp_controller_info="\"raid check result\":$hp_raid_check_result"
            fi
            hp_controller_info="$hp_controller_info,\"disk_error\":$diskError,\"desc\":\"$controller_name Raid check && S.M.A.R.T check\""

            hp_smart_check

            if [[ ! -z $hp_smart_check_result ]];then
                hp_controller_info="$hp_controller_info,$hp_smart_check_result"
            fi

            rm -rf /tmp/hpsPhy.log
            rm -rf /tmp/hpsLg.log
            hp_controller_info="{$hp_controller_info}"

        fi
    fi
}

function hp_smart_check(){

    sudo $hpssacli_cmd ctrl all show config detail > /tmp/hpraid.log

    hp_driver_type=`less /tmp/hpraid.log | grep -i -E 'Driver Name:\s+' | cut -d ':' -f2 | sed 's/ //g'`

    if [[ "$hp_driver_type" == "hpsa" ]] || [[ "$hp_driver_type" == "hpahcisr" ]];then
        
        physicaldisk_count=`less /tmp/hpraid.log | grep -i 'physicaldrive' | grep -vi 'port' | wc -l`
        for((j=0;j<$physicaldisk_count;j++));do
            device="-d cciss,$j /dev/sg0"
            smart_short_test $device
        done
        sleep 130s

        for((i=0;i<$physicaldisk_count;i++));do   

            cciss_index="cciss,$i"
            sudo $smartctl_cmd -d $cciss_index -a /dev/sg0 > /tmp/smartall$i.log

            phsical_disk_smart_heath=`sudo $smartctl_cmd -d $cciss_index -H /dev/sg0 | grep -E 'OK|PASSED'`
            
            serial_num=`less /tmp/smartall$i.log | grep -i 'Serial number' | cut -d':' -f 2 | sed 's/ //g'`

            if [[ -z $serial_num ]];then
                echo "command execute failure" > /dev/null 2>&1
                rm -rf /tmp/smartall$i.log
                continue
            fi

            isSata=`less /tmp/hpraid.log | grep -i -B 6 "$serial_num" | grep -i 'Interface Type' | grep -i 'SATA'`

            deviceId=`less /tmp/hpraid.log | grep -i -B 11 "$serial_num" | grep 'physicaldrive' | sed 's/ //g'`

            model=`less /tmp/hpraid.log | grep -i -A 3 "$serial_num" | grep 'Model' | cut -d ':' -f 2`
            #model=`less /tmp/smartall$i.log | grep -E 'Product|Device Model' | cut -d ':' -f 2 | sed 's/ //g'`

            if [[ -z $phsical_disk_smart_heath ]];then
                diskError=true
                phsical_disk_smart_heath=`sudo $smartctl_cmd  -d $cciss_index -H /dev/sg0 | sed '/^$/d' | sed -n '3,$p' |  tr -d '\n'`
                phsical_disk_smart_heath="${phsical_disk_smart_heath::150}..."
                # error_summary="command: $smartctl_cmd -d $cciss_index -H /dev/sg0 errordiskInfo:$serial_num Model:$model , $cciss_index smart error:$phsical_disk_smart_heath  & $error_summary "
                if [[ -z $error_summary ]];then
                    error_summary="{\"command\":\"$smartctl_cmd -d $cciss_index -H /dev/sg0\",\"error\":\"smart overall status error : $phsical_disk_smart_heath \",\"disk\":{\"serialNum\":\"$serial_num\",\"model\":\"$model\",\"extraInfo\":\"$deviceId\"}}"
                else
                    error_summary="$error_summary,{\"command\":\"$smartctl_cmd -d $cciss_index -H /dev/sg0\",\"error\":\"smart overall status error : $phsical_disk_smart_heath \",\"disk\":{\"serialNum\":\"$serial_num\",\"model\":\"$model\",\"extraInfo\":\"$deviceId\"}}"
                fi
                #TODO  Aske Lei about sg0
                update_failed_disk /dev/sg0 "$model" "$serial_num"
            fi

            if [[ -z $isSata ]];then

                transport_protol=`less /tmp/smartall$i.log | grep -i 'Transport protocol:' | cut -d ':' -f2 | sed 's/ //g' `
                if [[ -z $hp_smart_check_result ]];then
                    
                    hp_smart_check_result="{\"disk\":\"$deviceId\",\"smart_health\":\"$phsical_disk_smart_heath\",\"Transport protocol\":\"$transport_protol\",\"Serial Number\":\"$serial_num\"}"
                else
                    hp_smart_check_result="$hp_smart_check_result,{\"disk\":\"$deviceId\",\"smart_health\":\"$phsical_disk_smart_heath\",\"Transport protocol\":\"$transport_protol\",\"Serial Number\":\"$serial_num\"}"
                fi


            else
                device_model=`less /tmp/smartall$i.log | grep -i 'Device Model:' | cut -d ':' -f2 | sed 's/ //g' | tr '\n' ' '`
                if [[ -z $device_model ]];then
                    echo "command execute failure" > /dev/null 2>&1
                    rm -rf /tmp/smartall$i.log
                    continue
                fi
                sudo $smartctl_cmd -d $cciss_index -A  /dev/sg0 | sed '/^$/d' | sed -n '7,$p' > /tmp/smartvalue$i.log
                while read rawline;do
                    echo $rawline | awk '{print $1,$2,$3,$4,$5,$6,$7,$8,$9,$10}' | while read ID ATTRIBUTE_NAME FLAG VALUE WORST THRESH TYPE UPDATED WHEN_FAILED RAW_VALUE;do
                        echo "{\"ID\":\"$ID\",\"ATTRIBUTE_NAME\":\"$ATTRIBUTE_NAME\",\"FLAG\":\"$FLAG\",\"VALUE\":\"$VALUE\",\"WORST\":\"$WORST\",\"THRESH\":\"$THRESH\",\"TYPE\":\"$TYPE\",\"UPDATED\":\"$UPDATED\",\"WHEN_FAILED\":\"$WHEN_FAILED\",\"RAW_VALUE\":\"$RAW_VALUE\"}" >> /tmp/smartRaw$i.json                 
                    done 

                done < /tmp/smartvalue$i.log
                smart_info=""
                while read jsonline;do
                    if [[ -z `echo $jsonline | grep -i 'ID#'` ]] && [[  -z `echo $jsonline | grep -i 'Unknown_Attribute'` ]] ;then
                        if [[ -z $smart_info ]];then
                            smart_info="$jsonline"
                        else
                            smart_info="$smart_info,$jsonline"
                        fi
                        
                    fi

                done < /tmp/smartRaw$i.json

                if [[ -z $hp_smart_check_result ]];then
                    hp_smart_check_result="{\"disk\":\"$deviceId\",\"smart_health\":\"$phsical_disk_smart_heath\",\"Device Model\":\"$device_model\",\"Serial Number\":\"$serial_num\",\"attributes\":[$smart_info]}"
                else
                    hp_smart_check_result="$hp_smart_check_result,{\"disk\":\"$deviceId\",\"smart_health\":\"$phsical_disk_smart_heath\",\"Device Model\":\"$device_model\",\"Serial Number\":\"$serial_num\",\"attributes\":[$smart_info]}"

                fi
                rm -rf  /tmp/smartRaw$i.json
                rm -rf  /tmp/smartvalue$i.log


            fi
            rm -rf /tmp/smartall$i.log
            

        done 
        if [[ ! -z $hp_smart_check_result ]];then
            hp_smart_check_result="\"smart check result\":[$hp_smart_check_result]"
        fi

    fi
    rm -rf /tmp/hpraid.log
}

function megacli_raid_check(){

    if [[ `lspci | grep -i 'raid'` =~ .*MegaRAID.* ]];then
        megacli_install
        issue_count=`sudo $megacli_cmd -AdpAllInfo -aAll | grep -E 'Degrade|[[:space:]][[:space:]]Failed|[[:space:]][[:space:]]Offline' | awk '/[1-9]/ {print $0}' | wc -l`

        degrade=`sudo $megacli_cmd -AdpAllInfo -aAll | grep -E 'Degrade' | awk '/[0-9]/ {print $3}'`
        critical=`sudo $megacli_cmd -AdpAllInfo -aAll | grep -E 'Critical' | awk '/[0-9]/ {print $4}'`
        offline=`sudo $megacli_cmd -AdpAllInfo -aAll | grep -E '[[:space:]][[:space:]]Offline' | awk '/[0-9]/ {print $3}'`
        failed=`sudo $megacli_cmd -AdpAllInfo -aAll| grep -E '[[:space:]][[:space:]]Failed' | awk '/[0-9]/ {print $4}'`

        mega_health_status="\"logical Disk\":{\"Degraded\":\"$degrade\",\"Offline\":\"$offline\"},\"Physical Disk\":{\"Critical\":\"$critical\",\"Failed\":\"$failed\"}"

         #check overall issue
        if [[ $issue_count -ge 1 ]];then
            diskError=true
            # error_summary="command:megacli -AdpAllInfo -aAll | grep -E 'Degrade|[[:space:]][[:space:]]Failed|[[:space:]][[:space:]]Offline , Degraded :$degrade;Offline：$offline; Critical：$critical;Failed：$failed & $error_summary"
            if [[ -z $error_summary ]];then
                error_summary="{\"command\":\"megacli -AdpAllInfo -aAll | grep -E 'Degrade|[[:space:]][[:space:]]Failed|[[:space:]][[:space:]]Offline\",\"error\":\"raid overall status error : Degraded :$degrade;Offline：$offline; Critical：$critical;Failed：$failed \"}"
            else
                error_summary="$error_summary,{\"command\":\"megacli -AdpAllInfo -aAll | grep -E 'Degrade|[[:space:]][[:space:]]Failed|[[:space:]][[:space:]]Offline\",\"error\":\"raid overall status error : Degraded :$degrade;Offline：$offline; Critical：$critical;Failed：$failed \"}"
            fi
            sudo $megacli_cmd -CfgDsply -aALL > /tmp/Cfgdsply.txt
            failed_lines=`egrep -n -i  "Failed|Unconfigured(bad)" /tmp/Cfgdsply.txt | cut -d':' -f1`
 
            for failed_line in ${failed_lines}; do
                sed -n "1,${failed_line}p" /tmp/Cfgdsply.txt > /tmp/Cfgdsply_tofailed.txt
                tac /tmp/Cfgdsply_tofailed.txt > /tmp/backw_Cfgdsply.txt
             
                fadpt=`grep -m 1 "Adapter" /tmp/backw_Cfgdsply.txt | cut -d':' -f2 | sed -e "s/ //g"`
                enclID=`grep -m 1 "Enclosure Device ID" /tmp/backw_Cfgdsply.txt | cut -d':' -f2 | sed -e "s/ //g"`
                slot=`grep -m 1 "Slot Number" /tmp/backw_Cfgdsply.txt | cut -d':' -f2 | sed -e "s/ //g"`
                #spanref=`grep -m 1 "Span Reference" /tmp/backw_Cfgdsply.txt | cut -d':' -f2 | sed -e "s/ //g" | cut -d'x' -f2 | cut -c 2`
                row=`grep -m 1 "Physical Disk:" /tmp/backw_Cfgdsply.txt | cut -d':' -f2 | sed -e "s/ //g"`
 
                if [[ -z "${bad_drives_info}" ]]; then
                  #bad_drives_info="{\"adapter\": \"${fadpt}\", \"enclID\": \"${enclID}\", \"slot\": \"${slot}\", \"PhyDisk Num\": \"${row}\"}"
                  bad_drives_info="$enclID:$slot:$row"
                else
                  bad_drives_info="$enclID:$slot:$row,$bad_drives_info"
                fi
            done
            
            if [[ ! -z $bad_drives_info ]];then
                mega_health_status="$mega_health_status,\"bad_drives_info\":\"$bad_drives_info\""
                # error_summary=" bad drives :$bad_drives_info & $error_summary "
                if [[ -z $error_summary ]];then
                    error_summary="{\"command\":\"megacli -AdpAllInfo -aAll | grep -E 'Degrade|[[:space:]][[:space:]]Failed|[[:space:]][[:space:]]Offline\",\"error\":\"raid overall status error :$bad_drives_info\"}"
                else
                    error_summary="$error_summary,{\"command\":\"megacli -AdpAllInfo -aAll | grep -E 'Degrade|[[:space:]][[:space:]]Failed|[[:space:]][[:space:]]Offline\",\"error\":\"raid overall status error :$bad_drives_info\"}"
                fi
                #TODO
                update_failed_disk na na na
            fi
            # clean up temp files
            rm -f /tmp/Cfgdsply.txt
            rm -f /tmp/Cfgdsply_tofailed.txt
            rm -f /tmp/backw_Cfgdsply.txt

        fi
        
        #check physical disk  error status
        for line in `sudo $megacli_cmd -PDList -aAll | grep  'WWN:' | cut -d ':' -f2 | sed 's/^[ \t]*//g'`;do

            media_error=`sudo $megacli_cmd -PDList -aAll | grep -A 5 -E "WWN:\s+$line" | grep -i 'Media Error Count:' | awk '/[1-9]/ {print $0}' | cut -d ':' -f2 | sed 's/ //g'`
            firmware_state_error=`sudo $megacli_cmd -PDList -aAll | grep  -A 15 -E "WWN:\s+$line" | grep -i 'Firmware state:'  | awk '/Failed|bad|Offline/ {print $0}' | cut -d ':' -f2 | sed 's/ //g'`
            pdType=`sudo $megacli_cmd -PDList -aAll  | grep  -A 13 -E "WWN:\s+$line" | grep -i 'PD Type' | cut -d ':' -f 2 | sed 's/ //g'`
            slot=`sudo $megacli_cmd -PDList -aAll  | grep  -B 5 -E "WWN:\s+$line" | grep 'Slot Number' | cut -d ':' -f2`
            inQuery_data=`sudo $megacli_cmd -PDList -aAll  | grep  -A 23 -E "WWN:\s+$line"  | grep 'Inquiry Data' | cut -d':' -f2 | sed 's/^[ \t]*//g' | sed 's/[ \t]*$//g'`
            model=`echo $inQuery_data | awk '{print $1}'`
            count=`echo $inQuery_data | awk '{print NF}'`
            device_id=`sudo $megacli_cmd -PDList -aAll  | grep  -B 5 -E "WWN:\s+$line" | grep 'Device Id' | cut -d ':' -f2`
            enclosure_id=`sudo $megacli_cmd -PDList -aAll  | grep  -B 5 -E "WWN:\s+$line" | grep 'Enclosure Device ID' | cut -d ':' -f2`

            if [[ $count -gt 2 ]];then
                model=`echo $inQuery_data | awk '{print $2}'`
            fi

            if [[ -z $media_error ]];then
                    media_error=0
            fi
            #echo "media error $media_error,firmware_state_error $firmware_state_error"
            if [[ -z $firmware_state_error ]] && [[ $media_error -lt 100 ]];then
                echo 'good physical disk' > /dev/null 2>&1
            else
                diskError=true
                
                if [[ -z $firmware_state_error ]];then
                    firmware_state_error='Online'
                fi
                # error_summary="command: $megacli_cmd -PDList -aAll | grep -i -A 17 -E 'Slot Number: "$slot"' | grep -i 'Firmware state:',errordiskInfo:$inQuery_data: Model:$model Device Id:$device_id; Enclosure Device ID:$enclosure_id; Slot Number:$slot ;Media Error Count:$media_error; Firmware State:$firmware_state_error & $error_summary "
                if [[ -z $error_summary ]];then
                    error_summary="{\"command\":\"$megacli_cmd -PDList -aAll | grep -i -A 17 -E 'Slot Number: "$slot"' | grep -i 'Firmware state:'\",\"error\":\"raid status error :raid status of disk $inQuery_data is $firmware_state_error and media error count is $media_error\",\"disk\":{\"serial_num\":\"$inQuery_data\",\"model\":$model}}"
                else
                    error_summary="$error_summary,{\"command\":\"$megacli_cmd -PDList -aAll | grep -i -A 17 -E 'Slot Number: "$slot"' | grep -i 'Firmware state:'\",\"error\":\"raid status error :raid status of disk $inQuery_data is $firmware_state_error and media error count is $media_error\",\"disk\":{\"serial_num\":\"$inQuery_data\",\"model\":$model}}"
                fi
                #TODO
                update_failed_disk "$device_id" "$model" na
                
            fi
            if [[ -z $media_error ]];then
                    media_error=0
            fi
            
            if [[ -z $firmware_state_error ]];then
                    firmware_state_error='Online'
            fi
            if [[ -z $physical_disk_info ]];then
                physical_disk_info="{\"Slot Number\":\"$slot\",\"Media Error Count\":\"$media_error\",\"Firmware State\":\"$firmware_state_error\",\"Interface Type\":\"$pdType\",\"inquery_data\":\"$inQuery_data\"}"

            else
                physical_disk_info="$physical_disk_info,{\"Slot Number\":\"$slot\",\"Media Error Count\":\"$media_error\",\"Firmware State\":\"$firmware_state_error\",\"Interface Type\":\"$pdType\",\"inquery_data\":\"$inQuery_data\"}"

            fi
        done
        if [[ ! -z $physical_disk_info ]];then
           mega_health_status="$mega_health_status,\"physical disk status\":[$physical_disk_info]"

        fi
        for line in `sudo $megacli_cmd -LDInfo -Lall -aALL | grep -E -o  'Virtual Drive:\s+[0-9]{1,2}' | cut -d':' -f 2 | sed 's/ //g'`;do
            vir_drive="Virtual Drive: $line"
            vir_state=`sudo $megacli_cmd -LDInfo -Lall -aALL | egrep -i -A 8 "$vir_drive\s+(.*)" | egrep -i "State\s+:" |  cut -d':' -f 2 | sed 's/ //g'`
            raid_level=`sudo $megacli_cmd -LDInfo -Lall -aALL | egrep -i -A 8 "$vir_drive\s+(.*)" | egrep -i "RAID Level\s+:" |  cut -d':' -f 2 | sed 's/ //g'`
            
            if [[ $vir_state =~ "Optimal" ]];then
                echo "$vir_drive is good" > /dev/null 2>&1
            else
                diskError=true
                # error_summary="command: $megacli_cmd -LDInfo -Lall -aALL | egrep -i -A 8 'Virtual Drive: "$line"', errordiskInfo:$vir_drive:$vir_state & $error_summary "
                if [[ -z $error_summary ]];then
                    error_summary="{\"command\":\"$megacli_cmd -LDInfo -Lall -aALL | egrep -i -A 8 'Virtual Drive: "$line"\",\"error\":\"virtual raid status error :raid status of virtual disk $vir_drive is $vir_state\",\"disk\":{\"virtual disk\":\"$vir_drive\"}}"
                else
                    error_summary="$error_summary,{\"command\":\"$megacli_cmd -LDInfo -Lall -aALL | egrep -i -A 8 'Virtual Drive: "$line"\",\"error\":\"virtual raid status error :raid status of virtual disk $vir_drive is $vir_state\",\"disk\":{\"virtual disk\":\"$vir_drive\"}}"
                fi

            fi
            
            if [[ -z $virtual_disk_info ]];then
                virtual_disk_info="{\"Name\":\"$vir_drive\",\"RAID Level\":\"$raid_level\",\"State\":\"$vir_state\"}"
            else
                virtual_disk_info="$virtual_disk_info,{\"Name\":\"$vir_drive\",\"RAID Level\":\"$raid_level\",\"State\":\"$vir_state\"}"
            fi

        done
        if [[ ! -z $virtual_disk_info ]];then
            mega_health_status="$mega_health_status,\"logical disk status\":[$virtual_disk_info]"
        fi

        if [[ ! -z $mega_health_status ]];then
            mega_health_status="{$mega_health_status}"
            mega_check_result="\"raid check result\":$mega_health_status"

        fi

        # check mega raid controller overtemp
        timeout 60 $megacli_cmd -AdpEventLog -GetEvents -warning -fatal -f megacli.log -aALL
        overtemp=`tail -200 megacli.log | grep -i 'Controller temperature threshold exceeded'`
        if [[ ! -z $overtemp ]];then
            diskError=true
            if [[ -z $error_summary ]];then
                    error_summary="{\"command\":\"megacli_cmd -AdpEventLog -GetEvents -warning -fatal -f megacli.log -aALL\",\"error\":\"overtemp error\"}"
                else
                    error_summary="$error_summary,{\"command\":\"megacli_cmd -AdpEventLog -GetEvents -warning -fatal -f megacli.log -aALL\",\"error\":\"overtemp error\"}"
            fi

        fi
        megacli_smart_check

        mega_check_result="$mega_check_result,\"disk_error\":$diskError,\"desc\":\"MegaRAID  check && S.M.A.R.T check\""
        
        if [[ ! -z $mega_smart_check_result ]];then
            mega_check_result="$mega_check_result,$mega_smart_check_result"
        fi
        mega_check_result="{$mega_check_result}"

        rm -f MegaSAS.log*
        rm -f CmdTool.log*
    fi
}


function megacli_smart_check(){
    sudo $megacli_cmd -PDList -aAll > /tmp/megaraid.log
    for id in `less /tmp/megaraid.log | grep -i 'Device Id:' | grep -vi 'Enclosure' | cut -d ':' -f2 | sed 's/ //g'`;do
        deviceId=`sudo $smartctl_cmd --scan | grep -i "megaraid,$id" | sort -f -r | sed -n '1p' | cut -d'#' -f1`
        if [[ -z $deviceId ]];then
            deviceId="-d megaraid,$id /dev/sg0"
        fi
        smart_short_test $deviceId
    done
    sleep 130s

    for id in `less /tmp/megaraid.log | grep -i 'Device Id:' | grep -vi 'Enclosure' | cut -d ':' -f2 | sed 's/ //g'`;do
        deviceId=`sudo $smartctl_cmd --scan | grep -i "megaraid,$id" | sort -f -r | sed -n '1p' | cut -d'#' -f1`
        if [[ -z $deviceId ]];then
            deviceId="-d megaraid,$id /dev/sg0"
        fi
        mega_phsical_disk_smart_heath=`sudo $smartctl_cmd  $deviceId -H`

        if [[ ! -z `echo $mega_phsical_disk_smart_heath | grep -i 'INQUIRY failed'` ]];then
            continue
        fi

        if [[ ! -z `echo $mega_phsical_disk_smart_heath | grep -i 'sat+megaraid'` ]];then
            if [[ ! -z `echo $mega_phsical_disk_smart_heath | grep -E 'OK|PASSED'` ]];then
                echo 'good pd' > /dev/null 2>&1
            else
                deviceId="-d sat+megaraid,$id /dev/sg0"
            fi
            
        fi

        mega_phsical_disk_smart_heath=`sudo $smartctl_cmd  $deviceId -H | grep -E 'OK|PASSED'`

        sudo $smartctl_cmd $deviceId -a > /tmp/smart$id.log

        # serial_num=`less  /tmp/smart$id.log | grep -i 'Serial number' | cut -d':' -f 2 | sed 's/ //g'`
        serial_num=`less /tmp/megaraid.log | grep -e 'Device Id:\s$id' -A 25 | grep 'Inquiry Data' | cut -d':' -f 2 | awk '{print $NF}' | sed 's/ //g'`
        if [[ -z $serial_num ]];then
            serial_num=`less  /tmp/smart$id.log | grep -i 'Serial number' | cut -d':' -f 2 | sed 's/ //g'`
        fi
        model=`less  /tmp/smart$id.log | grep -E 'Product|Device Model' | cut -d ':' -f 2 | sed 's/ //g' | tr '\n' ' '`
        slot_num=`less /tmp/megaraid.log | grep -i  -B 6 -E "Device Id:\s+$id" | grep -i 'Slot Number' | sort -nr | head -n 1 | cut -d ':' -f2`
        enclosure_id=`less /tmp/megaraid.log | grep -i  -B 6 -E "Device Id:\s+$id" | grep -i 'Enclosure Device ID' | sort -nr | head -n 1 | cut -d ':' -f2`
        
        if [[ -z $mega_phsical_disk_smart_heath ]];then
            diskError=true
            mega_phsical_disk_smart_heath=`sudo $smartctl_cmd $deviceId -H  | sed '/^$/d' | sed -n '3,$p' | tr -d '\n'`
            # error_summary="command: $smartctl_cmd  $deviceId -H Serial_Number:$serial_num Model:$model Slot Number:$slot_num Device Id:$id Enclosure Device ID:$enclosure_id,smart error:$mega_phsical_disk_smart_heath & $error_summary"
            if [[ -z $error_summary ]];then
                error_summary="{\"command\":\"$smartctl_cmd  $deviceId -H\",\"error\":\"smart overall status error : $mega_phsical_disk_smart_heath\",\"disk\":{\"serial_num\":\"$serial_num\",\"model\":\"$model\"}}"
            else
                error_summary="$error_summary,{\"command\":\"$smartctl_cmd  $deviceId -H\",\"error\":\"smart overall status error : $mega_phsical_disk_smart_heath\",\"disk\":{\"serial_num\":\"$serial_num\",\"model\":\"$model\"}}"
            fi
        fi

        isSata=`less /tmp/megaraid.log | grep -i -A 8 -E "Device Id:\s+$id" | grep -i 'PD Type' | grep -i 'SATA'`


        if [[ -z $isSata ]];then
            if [[ -z $serial_num ]];then
                echo "command execute failure" > /dev/null 2>&1
                rm -rf  /tmp/smart$id.log
                continue
            fi
            transport_protol=`less  /tmp/smart$id.log | grep -i 'Transport protocol:' | cut -d ':' -f2 | sed 's/ //g'`
            # slot_num=`less /tmp/megaraid.log | grep -i  -B 6 -E "Device Id:\s+$id" | grep -i 'Slot Number' | sort -nr | head -n 1`

            if [[ -z $mega_smart_check_result ]];then
                mega_smart_check_result="{\"smart_health\":\"$mega_phsical_disk_smart_heath\",\"Slot Number\":\"$slot_num\",\"Transport protocol\":\"$transport_protol\",\"Serial Number\":\"$serial_num\"}"
            else
                mega_smart_check_result="$mega_smart_check_result,{\"smart_health\":\"$mega_phsical_disk_smart_heath\",\"Slot Number\":\"$slot_num\",\"Transport protocol\":\"$transport_protol\",\"Serial Number\":\"$serial_num\"}"
            fi

        else
            device_model=`less /tmp/smart$id.log  | grep -i 'Device Model:' | cut -d ':' -f2 | sed 's/ //g' | tr '\n' ' '`
            if [[ -z $device_model ]];then
                echo "command execute failure" > /dev/null 2>&1
                rm -rf  /tmp/smart$id.log
                continue
            fi
            
            # slot_num=`less /tmp/megaraid.log  | grep -i  -B 6 -E "Device Id:\s+$id" | grep -i 'Slot Number' | sort -nr | head -n 1`
            sudo $smartctl_cmd  $deviceId -A  | sed '/^$/d' | sed -n '7,$p' > /tmp/smartvalue$id.log
            while read rawline;do
                echo $rawline | awk '{print $1,$2,$3,$4,$5,$6,$7,$8,$9,$10}' | while read ID ATTRIBUTE_NAME FLAG VALUE WORST THRESH TYPE UPDATED WHEN_FAILED RAW_VALUE;do
                    echo "{\"ID\":\"$ID\",\"ATTRIBUTE_NAME\":\"$ATTRIBUTE_NAME\",\"FLAG\":\"$FLAG\",\"VALUE\":\"$VALUE\",\"WORST\":\"$WORST\",\"THRESH\":\"$THRESH\",\"TYPE\":\"$TYPE\",\"UPDATED\":\"$UPDATED\",\"WHEN_FAILED\":\"$WHEN_FAILED\",\"RAW_VALUE\":\"$RAW_VALUE\"}" >> /tmp/smartRaw$id.json                 
                done 

            done < /tmp/smartvalue$id.log
            smart_info=""
            while read jsonline;do
                if [[ -z `echo $jsonline | grep -i 'ID#'` ]] && [[  -z `echo $jsonline | grep -i 'Unknown_Attribute'` ]] ;then
                    if [[ -z $smart_info ]];then
                        smart_info="$jsonline"
                    else
                        smart_info="$smart_info,$jsonline"
                    fi
                        
                fi

            done < /tmp/smartRaw$id.json

            if [[ -z $mega_smart_check_result ]];then
                mega_smart_check_result="{\"Disk\":\"$deviceId\",\"Slot Number\":\"$slot_num\",\"smart_health\":\"$mega_phsical_disk_smart_heath\",\"Device Model\":\"$device_model\",\"Serial Number\":\"$serial_num\",\"attributes\":[$smart_info]}"
            else
                mega_smart_check_result="$mega_smart_check_result,{\"Disk\":\"$deviceId\",\"Slot Number\":\"$slot_num\",\"smart_health\":\"$mega_phsical_disk_smart_heath\",\"Device Model\":\"$device_model\",\"Serial Number\":\"$serial_num\",\"attributes\":[$smart_info]}"

            fi

            rm -rf  /tmp/smartRaw$id.json
            rm -rf  /tmp/smartvalue$id.log
        fi
        rm -rf  /tmp/smart$id.log

    done
    if [[ ! -z $mega_smart_check_result ]];then
        mega_smart_check_result="\"smart check result\":[$mega_smart_check_result]"
    fi
    rm -rf /tmp/megaraid.log

}
function storcli_raid_check() {
    if [[ `lspci | grep -i 'raid'` =~ .*MegaRAID.* ]]; then

        degrade=$(sudo storcli /cALL /vALL show | awk '/^ *[0-9]+\/[0-9]+/ && /Dgrd/' | wc -l)
        virtual_offline=$(sudo storcli /cALL /vALL show | awk '/^ *[0-9]+\/[0-9]+/ && /OfLn/' | wc -l)

        ubad=$(sudo storcli /cALL /eALL/sALL show | awk '/^ *Drive.*State/ {p=1} p && /UBad/ {count++} END{print count+0}')
        physical_offline=$(sudo storcli /cALL /eALL/sALL show | awk '/^ *Drive.*State/ {p=1} p && /Offln/ {count++} END{print count+0}')


        issue_count=$((degrade + virtual_offline + ubad + physical_offline))

        storcli_health_status="\"logical Disk\":{\"Degraded\":\"$degrade\",\"virtual_offline\":\"$virtual_offline\"},\"Physical Disk\":{\"ubad\":\"$ubad\",\"physical_offline\":\"$physical_offline\"}"
        if [[ $issue_count -ge 1 ]]; then
            diskError=true

            if [[ -z $error_summary ]]; then
                error_summary="{\"command\":\"sudo storcli /cALL /vALL show | awk '/^ *[0-9]+\\/[^ ]+/ && /Dgrd/|/OfLn/' && sudo storcli /cALL /eALL/sALL show | awk '/^ *Drive.*State/ {p=1} p && /UBad/|Offln/'\",\"error\":\"raid overall status error : Degraded :$degrade; virtual_offline :$virtual_offline; ubad : $ubad; physical_offline : $physical_offline\"}"
            else
                error_summary="$error_summary,{\"command\":\"sudo storcli /cALL /vALL show | awk '/^ *[0-9]+\\/[^ ]+/ && /Dgrd/|/OfLn/' && sudo storcli /cALL /eALL/sALL show | awk '/^ *Drive.*State/ {p=1} p && /UBad/|Offln/'\",\"error\":\"raid overall status error : Degraded :$degrade; virtual_offline :$virtual_offline; ubad : $ubad; physical_offline : $physical_offline\"}"
            fi

            sudo storcli /cALL/eALL/sALL show > /tmp/storcli_full_show.txt

            bad_drives_info=""
            failed_lines=$(egrep -n -i '^[[:space:]]*[0-9]+:[0-9]+[[:space:]]+.*(UBad|Offln)' /tmp/storcli_full_show.txt | cut -d':' -f1)

            for failed_line in ${failed_lines}; do
                content=$(sed -n "1,${failed_line}p" /tmp/storcli_full_show.txt | tac)

                eid_slt=$(echo "$content" | awk 'NR==1 {print $1}')
                enclID=${eid_slt%%:*}
                slot=${eid_slt##*:}
                did=$(echo "$content" | awk 'NR==1 {print $2}')

                if [[ -n "$enclID" && -n "$slot" && -n "$did" ]]; then
                    info="enclID:slot:did - ${enclID}:${slot}:${did}"
                    if [[ -z "$bad_drives_info" ]]; then
                        bad_drives_info="$info"
                    else
                        bad_drives_info="${info},${bad_drives_info}"
                    fi
                fi
            done

            sudo storcli /cALL /vALL show > /tmp/storcli_virtual_show.txt

            virtual_failed_lines=$(egrep -n -i '^[[:space:]]*[0-9]+/[0-9]+[[:space:]]+.*(Dgrd|OfLn)' /tmp/storcli_virtual_show.txt | cut -d':' -f1)

            for failed_line in ${virtual_failed_lines}; do
                content=$(sed -n "1,${failed_line}p" /tmp/storcli_virtual_show.txt | tac)

                dg_vd=$(echo "$content" | awk '/^[0-9]+\/[0-9]+/ {print $1}')
                if [[ -n "$dg_vd" ]]; then
                    info="dg_vd - ${dg_vd}"
                    if [[ -z "$bad_drives_info" ]]; then
                        bad_drives_info="$info"
                    else
                        bad_drives_info="${info},${bad_drives_info}"
                    fi
                fi

            done

            if [[ ! -z $bad_drives_info ]]; then
                storcli_health_status="$storcli_health_status,\"bad_drives_info\":\"$bad_drives_info\""

                if [[ -z $error_summary ]]; then
                    error_summary="{\"command\":\"storcli /c0 /eall /sall show all\",\"error\":\"raid overall status error : $bad_drives_info\"}"
                else
                    error_summary="$error_summary,{\"command\":\"storcli /c0 /eall /sall show all\",\"error\":\"raid overall status error : $bad_drives_info\"}"
                fi

                update_failed_disk na na na
            fi
            rm -f /tmp/storcli_full_show.txt
        fi
        storcli_check_result="{\"raid check result\":{$storcli_health_status}}"
        storcli_check_result="$storcli_check_result,\"disk_error\":$diskError,\"desc\":\"MegaRAID  check\""
    fi
}


function storcli_smart_check() {
    sudo storcli /cALL/eALL/sALL show all > /tmp/megaraid.log
    for id in $($smartctl_cmd --scan | grep -i "megaraid" | awk '{print $3}' | sed 's/megaraid,//'); do
        deviceId=$(sudo $smartctl_cmd --scan | grep -w "megaraid,$id" | cut -d' ' -f1-3)
        if [[ -z $deviceId ]]; then
            deviceId="/dev/sg0 -d megaraid,$id"
        fi
        smart_short_test $deviceId
    done
    sleep 130s

    for id in $($smartctl_cmd --scan | grep -i "megaraid" | awk '{print $3}' | sed 's/megaraid,//');do
        deviceId=$(sudo $smartctl_cmd --scan | grep -w "megaraid,$id" | cut -d' ' -f1-3)
        if [[ -z $deviceId ]];then
            deviceId="/dev/sg0 -d megaraid,$id"
        fi
        mega_phsical_disk_smart_heath=`sudo $smartctl_cmd  $deviceId -H`

        if [[ $mega_phsical_disk_smart_heath =~ "INQUIRY failed" ]]; then
            continue
        fi

        if [[ $mega_phsical_disk_smart_heath =~ "sat+megaraid" ]]; then
            if [[ $mega_phsical_disk_smart_heath =~ "OK" || $mega_phsical_disk_smart_heath =~ "PASSED" ]]; then
                echo 'good pd' > /dev/null 2>&1
            else
                deviceId="-d sat+megaraid,$id /dev/sg0"
            fi
        fi

        mega_phsical_disk_smart_heath=`sudo $smartctl_cmd  $deviceId -H | grep -E 'OK|PASSED'`

        sudo $smartctl_cmd $deviceId -a > /tmp/smart$id.log

        serial_num=$(awk -v id="$id" '
                     $0 ~ /^Drive \/c/ {drive=$2}
                     $2 == id {print drive}
                   ' /tmp/megaraid.log | head -n1 | xargs -I{} awk -v d="{}" '
                     $0 ~ "Drive " d " Device attributes" {found=1}
                     found && $1 == "SN" {gsub(/ /, "", $3); print $3; exit}
                   ' /tmp/megaraid.log)

        if [[ -z $serial_num ]];then
            serial_num=`less  /tmp/smart$id.log | grep -i 'Serial number' | cut -d':' -f 2 | sed 's/ //g'`
        fi
        model=`grep -Ei 'Product|Device Model' /tmp/smart$id.log | cut -d':' -f2 | sed 's/ //g'`
        slot_num=$(grep -E "^[0-9]+:[0-9]+" /tmp/megaraid.log | awk -v id="$id" '$2 == id {split($1, a, ":"); print a[2]}')
        enclosure_id=$(grep -E "^[0-9]+:[0-9]+" /tmp/megaraid.log | awk -v id="$id" '$2 == id {split($1, a, ":"); print a[1]}')


        if [[ -z $mega_phsical_disk_smart_heath ]];then
            diskError=true
            update_failed_disk "$deviceId" "$model" "$serial_num"
            mega_phsical_disk_smart_heath=`sudo $smartctl_cmd $deviceId -H  | sed '/^$/d' | sed -n '3,$p' | tr -d '\n'`
            if [[ -z $error_summary ]];then
                error_summary="{\"command\":\"$smartctl_cmd  $deviceId -H\",\"error\":\"smart overall status error : $mega_phsical_disk_smart_heath\",\"disk\":{\"serial_num\":\"$serial_num\",\"model\":\"$model\"}}"
            else
                error_summary="$error_summary,{\"command\":\"$smartctl_cmd  $deviceId -H\",\"error\":\"smart overall status error : $mega_phsical_disk_smart_heath\",\"disk\":{\"serial_num\":\"$serial_num\",\"model\":\"$model\"}}"
            fi
        fi

        isSata=$(grep -i "^[0-9]\+:[0-9]\+" /tmp/megaraid.log | awk -v id="$id" '$2 == id && $7 ~ /SATA/ {print "true"}')


        if [[ -z $isSata ]];then
            if [[ -z $serial_num ]];then
                echo "command execute failure" > /dev/null 2>&1
                rm -rf  /tmp/smart$id.log
                continue
            fi
            transport_protol=`less  /tmp/smart$id.log | grep -i 'Transport protocol:' | cut -d ':' -f2 | sed 's/ //g'`
            if [[ -z $mega_smart_check_result ]];then
                mega_smart_check_result="{\"smart_health\":\"$mega_phsical_disk_smart_heath\",\"Slot Number\":\"$slot_num\",\"Transport protocol\":\"$transport_protol\",\"Serial Number\":\"$serial_num\"}"
            else
                mega_smart_check_result="$mega_smart_check_result,{\"smart_health\":\"$mega_phsical_disk_smart_heath\",\"Slot Number\":\"$slot_num\",\"Transport protocol\":\"$transport_protol\",\"Serial Number\":\"$serial_num\"}"
            fi

        else
            device_model=`grep -Ei 'Product|Device Model' /tmp/smart$id.log | cut -d':' -f2 | sed 's/ //g'`
            if [[ -z $device_model ]];then
                echo "command execute failure" > /dev/null 2>&1
                rm -rf  /tmp/smart$id.log
                continue
            fi
            sudo $smartctl_cmd  $deviceId -A  | sed '/^$/d' | sed -n '7,$p' > /tmp/smartvalue$id.log
            while read rawline;do
                echo $rawline | awk '{print $1,$2,$3,$4,$5,$6,$7,$8,$9,$10}' | while read ID ATTRIBUTE_NAME FLAG VALUE WORST THRESH TYPE UPDATED WHEN_FAILED RAW_VALUE;do
                    echo "{\"ID\":\"$ID\",\"ATTRIBUTE_NAME\":\"$ATTRIBUTE_NAME\",\"FLAG\":\"$FLAG\",\"VALUE\":\"$VALUE\",\"WORST\":\"$WORST\",\"THRESH\":\"$THRESH\",\"TYPE\":\"$TYPE\",\"UPDATED\":\"$UPDATED\",\"WHEN_FAILED\":\"$WHEN_FAILED\",\"RAW_VALUE\":\"$RAW_VALUE\"}" >> /tmp/smartRaw$id.json
                done

            done < /tmp/smartvalue$id.log
            smart_info=""
            while read jsonline;do
                if [[ -z `echo $jsonline | grep -i 'ID#'` ]] && [[  -z `echo $jsonline | grep -i 'Unknown_Attribute'` ]] ;then
                    if [[ -z $smart_info ]];then
                        smart_info="$jsonline"
                    else
                        smart_info="$smart_info,$jsonline"
                    fi

                fi

            done < /tmp/smartRaw$id.json

            if [[ -z $mega_smart_check_result ]];then
                mega_smart_check_result="{\"Disk\":\"$deviceId\",\"Slot Number\":\"$slot_num\",\"smart_health\":\"$mega_phsical_disk_smart_heath\",\"Device Model\":\"$device_model\",\"Serial Number\":\"$serial_num\",\"attributes\":[$smart_info]}"
            else
                mega_smart_check_result="$mega_smart_check_result,{\"Disk\":\"$deviceId\",\"Slot Number\":\"$slot_num\",\"smart_health\":\"$mega_phsical_disk_smart_heath\",\"Device Model\":\"$device_model\",\"Serial Number\":\"$serial_num\",\"attributes\":[$smart_info]}"

            fi

            rm -rf  /tmp/smartRaw$id.json
            rm -rf  /tmp/smartvalue$id.log
        fi
        rm -rf  /tmp/smart$id.log

    done
    if [[ ! -z $mega_smart_check_result ]];then
        mega_smart_check_result="\"smart check result\":[$mega_smart_check_result]"
    fi
    rm -rf /tmp/megaraid.log

}
function storcli_history_check(){
    if [[ `lspci | grep -i 'raid'` =~ .*MegaRAID.* ]]; then
        storcli_cmd=`which storcli 2>/dev/null`
        if [[ -z $storcli_cmd ]]; then
            storcli_cmd=`which storcli64 2>/dev/null`
        fi
        if [[ ! -x $storcli_cmd ]]; then
            return
        fi

        current_timestamp=$(date +%s)
        thirty_days_ago=$((current_timestamp - 30*24*60*60))

        sudo $storcli_cmd /cALL show events > /tmp/storcli_events.log

        pd_failed_events=$(awk '
        BEGIN { RS="seqNum:"; FS="\n"; IGNORECASE=1 }
        NR > 1 {
            event = "seqNum:" $0;
            if (event ~ /Event Description:.*Pd failed/) {
                print event;
            }
        }
        ' /tmp/storcli_events.log)

        if [[ -n "$pd_failed_events" && "$pd_failed_events" == *"seqNum"* ]]; then
            sudo $storcli_cmd /cALL/eALL/sALL show all > /tmp/storcli_disks.log
            storcli_history_check_result=""
            failed_pd_info=""
            while IFS= read -r event_block; do
                if [[ -n "$event_block" && "$event_block" == *"Pd failed"* ]]; then
                event_time=$(echo "$event_block" | grep -o 'Time:.*Code:' | sed 's/Time: //;s/ Code://')
                pd_info=$(echo "$event_block" | grep -o 'PD [^(]*([^)]*)')
                event_timestamp=$(date -d "$event_time" +%s 2>/dev/null)
                if [[ -z "$event_timestamp" ]]; then
                    event_timestamp=$(date -d "$(echo $event_time | sed 's/\([0-9]*\) \([A-Za-z]*\) \([0-9]*\) \([0-9:]*\) \([0-9]*\)/\2 \1, \5 \4/')" +%s 2>/dev/null)
                fi
                if [[ -n "$event_timestamp" && "$event_timestamp" -lt "$thirty_days_ago" ]]; then
                    continue
                fi

                pd_hex=$(echo "$pd_info" | grep -o 'PD [0-9a-fA-F]*' | awk '{print $2}')
                enclosure_hex=$(echo "$pd_info" | grep -o 'e0x[0-9a-fA-F]*' | sed 's/e0x//')
                slot_num=$(echo "$pd_info" | grep -o 's[0-9]*' | sed 's/s//')

                serial_num=""
                model=""

                if [[ -n "$enclosure_hex" && -n "$slot_num" ]]; then
                    enclosure_dec=$((16#$enclosure_hex))
                    disk_info=$(grep -A 30 -E "Drive /c[0-9]+/e$enclosure_dec/s$slot_num" /tmp/storcli_disks.log)
                    serial_num=$(echo "$disk_info" | grep -i "SN" | cut -d'=' -f2 | xargs)
                    model=$(echo "$disk_info" | grep -i "Model Number" | cut -d'=' -f2 | xargs)
                fi

                if [[ -z "$serial_num" ]]; then
                    serial_num="Unknown"
                fi
                if [[ -z "$model" ]]; then
                    model="Unknown"
                fi

                if [[ -z "$failed_pd_info" ]]; then
                    failed_pd_info="{\"PD\":\"$pd_info\",\"Time\":\"$event_time\",\"Serial\":\"$serial_num\",\"Model\":\"$model\"}"
                else
                    failed_pd_info="$failed_pd_info,{\"PD\":\"$pd_info\",\"Time\":\"$event_time\",\"Serial\":\"$serial_num\",\"Model\":\"$model\"}"
                fi

                event_desc=$(echo "$event_block" | grep "Event Description:" | sed 's/Event Description: //')
                diskError=true

                update_failed_disk "PD:$pd_info" "$model" "$serial_num"

                if [[ -z "$error_summary" ]]; then
                    error_summary="{\"command\":\"$storcli_cmd /cALL show events\",\"error\":\"RAID History fault case: $event_desc\",\"disk\":{\"serial_num\":\"$serial_num\",\"model\":\"$model\"}}"
                else
                    error_summary="$error_summary,{\"command\":\"$storcli_cmd /cALL show events\",\"error\":\"RAID History fault case: $event_desc\",\"disk\":{\"serial_num\":\"$serial_num\",\"model\":\"$model\"}}"
                fi
                fi
            done < <(echo "$pd_failed_events" | awk 'BEGIN{RS="seqNum:";FS="\n";ORS="\n--SEP--\n"} NR>1{print "seqNum:"$0}' | grep -v "^$" | tr -d "\r")

            if [[ ! -z "$failed_pd_info" ]]; then
                storcli_history_check_result="{\"raid_events_check\":true,\"failed_disks\":[$failed_pd_info]}"
            fi
        else
            storcli_history_check_result="{\"raid_events_check\":true,\"failed_disks\":[]}"
        fi

        #sudo $storcli_cmd /cALL delete events

        rm -f /tmp/storcli_events.log
        rm -f /tmp/storcli_disks.log
    fi
}



function adaptec_raid_check(){
    if [[ `lspci | grep -i 'raid'` =~ .*Adaptec.* ]];then
        arcconf_install
        controller_name=`sudo $arcconf_cmd getconfig 1 AD |  grep -i -E 'Controller Model\s+:' | cut -d':' -f 2`
        controller_status=`sudo $arcconf_cmd getconfig 1 AD | grep -i -E 'Controller Status\s+:' | cut -d':' -f 2`
        sudo $arcconf_cmd getconfig 1 PD | grep -E 'Serial number' | cut -d ':' -f2 | sed 's/^[ \t]*//g' > /tmp/adaptecphydevice.log
        while read line;do
            serial_num=$line
            device_name=`sudo $arcconf_cmd getconfig 1 PD | grep -B 10 "Serial number\s+:\s+$line" | grep 'Enclosure'`
            if [[  $device_name =~ .*Enclosure.* ]];then
                echo 'not hard drive' > /dev/null 2>&1
                continue
            fi
            status=`sudo $arcconf_cmd getconfig 1 PD | grep -B 10 -E "Serial number\s+:\s+$line" | grep -i 'state' | cut -d':' -f 2 |  tr -d '\n' | awk '{print $1}'`
            vendor=`sudo $arcconf_cmd getconfig 1 PD | grep -B 10 -E "Serial number\s+:\s+$line" | grep -i 'Vendor' | cut -d':' -f 2 |  tr -d '\n' | awk '{print $1}'`
            model=`sudo $arcconf_cmd getconfig 1 PD | grep -B 10 -E "Serial number\s+:\s+$line" | grep -i 'Model' | cut -d':' -f 2 |  tr -d '\n' | awk '{print $1}'`
            disk_interface_type=`sudo $arcconf_cmd getconfig 1 PD | grep -B 10 -E "Serial number\s+:\s+$line" | grep -i 'Transfer Speed' | cut -d':' -f 2 |  tr -d '\n' | awk '{print $1}'`
            device=`sudo $arcconf_cmd getconfig 1 PD | grep -B 12 -E "Serial number\s+:\s+$line" | grep -i 'Device #' | sed 's/^[ \t]*//g'`
            if [[ $status =~ "Online" ]] || [ -z $status ];then
                echo 'good pd' > /dev/null 2>&1
            elif [[ $status == "" ]]; then
                echo 'not hard drive' > /dev/null 2>&1
                continue
            else
                diskError=true
                # error_summary="command: $arcconf_cmd getconfig 1 PD | grep -B 10 '"$line"' | grep -i 'state' errordiskInfo:$serial_num Model:$model ,$device:$status & $error_summary "
                if [[ -z $error_summary ]];then
                    error_summary="{\"command\":\"$arcconf_cmd getconfig 1 PD | grep -B 10 '"$line"'\",\"error\":\"raid status error :raid status of disk $device is $status\",\"disk\":{\"serial_num\":\"$inQuery_data\",\"model\":\"$model\"}}"
                else
                    error_summary="$error_summary,{\"command\":\"$arcconf_cmd getconfig 1 PD | grep -B 10 '"$line"'\",\"error\":\"raid status error :raid status of disk $device is $status\",\"disk\":{\"serial_num\":\"$inQuery_data\",\"model\":\"$model\"}}"
                fi
            fi
            if [[ -z $adpaPdisk ]];then
                adpaPdisk="{\"disk\":\"$device\",\"status\":\"$status\",\"Interface Type\":\"$disk_interface_type\",\"Serial number\":\"$serial_num\",\"Vendor\":\"$vendor\",\"model\":\"$model\"}"
            else
                adpaPdisk="{\"disk\":\"$device\",\"status\":\"$status\",\"Interface Type\":\"$disk_interface_type\",\"Serial number\":\"$serial_num\",\"Vendor\":\"$vendor\",\"model\":\"$model\"},$adpaPdisk"
            fi

        done < /tmp/adaptecphydevice.log

        if [[ ! -z $adpaPdisk ]];then
            adpaPdisk="\"physical disk status\":[$adpaPdisk]"
        fi

        sudo $arcconf_cmd getconfig 1 LD | grep -i -E 'Logical device name\s+:' | sed '/^$/d' > /tmp/adapteclgdevice.log
        while read line ; do
            device=`echo $line | cut -d':' -f 2`
            status=`sudo $arcconf_cmd getconfig 1 LD | grep -A 4 "$line" | grep -i 'Status of logical device' | cut -d':' -f 2 | tr -d '\n' | awk '{print $1}'`
            raid_level=`sudo $arcconf_cmd getconfig 1 LD | grep -A 4 "$line" | grep -i 'RAID level' | cut -d':' -f 2 | tr -d '\n' | awk '{print $1}'`
            if [[ $status =~ 'Optimal' ]] || [ -z $status ];then
                echo 'good pd' > /dev/null 2>&1
            else
                diskError=true
                # error_summary="command: $arcconf_cmd getconfig 1 LD | grep -A 4 '"$line"'| grep -i 'Status of logical device' , $device:$status & $error_summary "
                if [[ -z $error_summary ]];then
                    error_summary="{\"command\":\"$arcconf_cmd getconfig 1 LD | grep -A 4 '"$line"'| grep -i 'Status of logical device'\",\"error\":\"virtual raid status error :raid status of virtual disk $device is $status\",\"disk\":{\"virtual disk\":\"$device \"}}"
                else
                    error_summary="$error_summary,{\"command\":\"$arcconf_cmd getconfig 1 LD | grep -A 4 '"$line"'| grep -i 'Status of logical device'\",\"error\":\"virtual raid status error :raid status of virtual disk $device is $status\",\"disk\":{\"virtual disk\":\"$device \"}}"
                fi
            fi
            if [[ -z $adpaLdisk ]];then
                adpaLdisk="{\"disk\":\"$device\",\"status\":\"$status\",\"RAID Level\":\"$raid_level\"}"
            else
                adpaLdisk="{\"disk\":\"$device\",\"status\":\"$status\",\"RAID Level\":\"$raid_level\"},$adpaLdisk"
            fi

        done < /tmp/adapteclgdevice.log

        if [[ ! -z $adpaLdisk ]];then
            adpaLdisk="\"logical disk status\":[$adpaLdisk]"
        fi

        adpt_raid_check_result="\"controller\":\"$controller_name\",\"status\":\"$controller_status\""

        if [[ ! -z $adpaPdisk ]];then
           adpt_raid_check_result="$adpt_raid_check_result,$adpaPdisk"
        fi
        if [[ ! -z $adpaLdisk ]];then
            adpt_raid_check_result="$adpt_raid_check_result,$adpaLdisk"
        fi
        adpt_raid_check_result="{$adpt_raid_check_result}"

        if [[ ! -z $adpt_raid_check_result ]];then
            adpt_check_result="\"raid check result\":$adpt_raid_check_result"
        fi
        adaptec_smart_check
        if [[ ! -z $adaptec_smart_check_result ]];then
            adpt_check_result="$adpt_check_result,$adaptec_smart_check_result"
        fi
        adpt_check_result="$adpt_check_result,\"disk_error\":$diskError,\"desc\":\"Adaptec Raid & S.M.A.R.T check\""
        
        rm -rf /tmp/adapteclgdevice.log
        rm -rf /tmp/adaptecphydevice.log
        adpt_check_result="{$adpt_check_result}"

    fi
}

function adaptec_smart_check(){

    sudo $arcconf_cmd getconfig 1 PD > /tmp/adaptecraid.log
    physicaldisk_count=`less /tmp/adaptecraid.log  | grep -i 'Device #' | wc -l`
    for ((j=1;j<=$physicaldisk_count;j++));do
        disk_index="/dev/sg$j"
        smart_short_test $disk_index 
    done
    sleep 130s

    for ((i=1;i<=$physicaldisk_count;i++));do
        disk_index="/dev/sg$i"
        sudo $smartctl_cmd -a $disk_index > /tmp/smart$i.log
        if [[ ! -z `less /tmp/smart$i.log | grep -i 'No such device'` ]];then
            rm -rf /tmp/smart$i.log
            continue
        fi

        if [[ ! -z `less /tmp/smart$i.log | grep -i 'INQUIRY failed'` ]];then
            rm -rf /tmp/smart$i.log
            continue
        fi
        adap_physical_smart_status=`sudo $smartctl_cmd -H $disk_index | grep -E 'PASSED|OK'`
        isSata=`less /tmp/adaptecraid.log | grep -i -A 6 "$deviceId" | grep -i 'Transfer Speed' | grep -i 'sata'`
        serial_num=`less /tmp/smart$i.log | grep -i 'Serial Number:' | cut -d ':' -f2 | sed 's/ //g'`
        model=`less /tmp/smart$i.log | grep -E 'Product|Device Model' | cut -d ':' -f2 | sed 's/ //g' | tr '\n' ' '`

        if [[ -z $adap_physical_smart_status ]];then
            diskError=true
            adap_physical_smart_status=`sudo $smartctl_cmd -H  $disk_index | sed '/^$/d' | sed -n '3,$p' | tr -d '\n'`
            # error_summary="command: $smartctl_cmd -H $disk_index  errordiskInfo:$serial_num Model:$model , $disk_index smart error:$adap_physical_smart_status & $error_summary "
            if [[ -z $error_summary ]];then
                error_summary="{\"command\":\"$smartctl_cmd -H $disk_index \",\"error\":\"smart overall status error :$adap_physical_smart_status\",\"disk\":{\"serial_num\":\"$serial_num\",\"model\":\"$model\"}}"
            else
                error_summary="$error_summary,{\"command\":\"$smartctl_cmd -H $disk_index \",\"error\":\"smart overall status error :$adap_physical_smart_status\",\"disk\":{\"serial_num\":\"$serial_num\",\"model\":\"$model\"}}"
            fi
            
        fi
        let j=i-1

        deviceId="Device #$j"
        
        if [[ -z $isSata ]];then
            vendor=`less /tmp/smart$i.log | grep -i 'Vendor:' | cut -d ':' -f2 | sed 's/ //g'`
            if [[ -z $vendor ]];then
                echo "command execute failure" > /dev/null 2>&1
                rm -rf /tmp/smart$i.log
                continue
            fi
            product=`less /tmp/smart$i.log | grep -i 'Product:' | cut -d ':' -f2 | sed 's/ //g'`
            transport_protol=`less /tmp/smart$i.log | grep -i 'Transport protocol:' | cut -d ':' -f2 | sed 's/ //g'`
            
            if [[ -z $adaptec_smart_check_result ]];then
                adaptec_smart_check_result="{\"smart_health\":\"$adap_physical_smart_status\",\"Disk\":\"$deviceId\",\"Transport protocol\":\"$transport_protol\",\"Serial Number\":\"$serial_num\"}"
            else
                adaptec_smart_check_result="$adaptec_smart_check_result,{\"smart_health\":\"$adap_physical_smart_status\",\"Disk\":\"$deviceId\",\"Transport protocol\":\"$transport_protol\",\"Serial Number\":\"$serial_num\"}"
            fi
        else
            device_model=`less /tmp/smart$i.log | grep -i 'Device Model:' | cut -d ':' -f2 | sed 's/ //g' | tr '\n' ' '`
            
            if [[ -z $device_model ]];then
                echo "command execute failure" > /dev/null 2>&1
                rm -rf /tmp/smart$i.log
                continue
            fi
            
            sudo $smartctl_cmd -A  $disk_index| sed '/^$/d' | sed -n '7,$p' > /tmp/smartvalue$i.log
            while read rawline;do
                echo $rawline | awk '{print $1,$2,$3,$4,$5,$6,$7,$8,$9,$10}' | while read ID ATTRIBUTE_NAME FLAG VALUE WORST THRESH TYPE UPDATED WHEN_FAILED RAW_VALUE;do
                    echo "{\"ID\":\"$ID\",\"ATTRIBUTE_NAME\":\"$ATTRIBUTE_NAME\",\"FLAG\":\"$FLAG\",\"VALUE\":\"$VALUE\",\"WORST\":\"$WORST\",\"THRESH\":\"$THRESH\",\"TYPE\":\"$TYPE\",\"UPDATED\":\"$UPDATED\",\"WHEN_FAILED\":\"$WHEN_FAILED\",\"RAW_VALUE\":\"$RAW_VALUE\"}" >> /tmp/smartRaw$i.json                 
                done 

            done < /tmp/smartvalue$i.log
            smart_info=""
            while read jsonline;do
                if [[ -z `echo $jsonline | grep -i 'ID#'` ]] && [[  -z `echo $jsonline | grep -i 'Unknown_Attribute'` ]] ;then
                    if [[ -z $smart_info ]];then
                        smart_info="$jsonline"
                    else
                        smart_info="$smart_info,$jsonline"
                    fi
                        
                fi

            done < /tmp/smartRaw$i.json

            if [[ -z $adaptec_smart_check_result ]];then
                adaptec_smart_check_result="{\"Disk\":\"$deviceId\",\"smart_health\":\"$adap_physical_smart_status\",\"Device Model\":\"$device_model\",\"Serial Number\":\"$serial_num\",\"attributes\":[$smart_info]}"
            else
                adaptec_smart_check_result="$adaptec_smart_check_result,{\"Disk\":\"$deviceId\",\"smart_health\":\"$adap_physical_smart_status\",\"Device Model\":\"$device_model\",\"Serial Number\":\"$serial_num\",\"attributes\":[$smart_info]}"

            fi
            rm -rf  /tmp/smartRaw$i.json
            rm -rf  /tmp/smartvalue$i.log

        fi
        rm -rf /tmp/smart$i.log

    done

    if [[ ! -z $adaptec_smart_check_result ]];then
            adaptec_smart_check_result="\"smart check result\":[$adaptec_smart_check_result]"
    fi
    rm -rf /tmp/adaptecraid.log

}



function main(){
    if [[ -s /tmp/diskHealthChecklock.log ]];then
        create_time=`stat -c %Y /tmp/diskHealthChecklock.log`
        current_time=`date +%s`
        if [ $[ $current_time - $create_time ] -gt  259200 ];then
            rm -rf /tmp/diskHealthChecklock.log
        else
            echo "{\"disk_check_result\":\"detect script is running,please wait for checking result\"}"
            exit 0

        fi
       
    fi

    echo "start" > /tmp/diskHealthChecklock.log
    smartctl_env_config
    smart_check
    storcli_raid_check
    storcli_smart_check
    storcli_history_check
    hp_raid_check
    adaptec_raid_check
    if [[ ! -z $all_smarts ]];then
        if [[ -z $all_health ]];then
            all_health="\"disk_check_result\":$all_smarts"
        else
            all_health="$all_health,\"disk_check_result\":$all_smarts"
        fi

    fi

    if [[ ! -z $storcli_check_result ]];then
        if [[ -z $all_health ]];then
            all_health="\"disk_check_result\":$storcli_check_result"
        else
            all_health="$all_health,\"disk_check_result\":$storcli_check_result"
        fi
    fi

    if [[ ! -z $storcli_history_check_result ]];then
        if [[ -z $all_health ]];then
            all_health="\"disk_check_result\":$storcli_history_check_result"
        else
            all_health="$all_health,\"disk_check_result\":$storcli_history_check_result"
        fi
    fi

    if [[ ! -z $mega_smart_check_result ]];then
        if [[ -z $all_health ]];then
            all_health="\"disk_check_result\":$mega_smart_check_result"
        else
            all_health="$all_health,\"disk_check_result\":$mega_smart_check_result"
        fi
    fi



    if [[ ! -z $hp_controller_info ]];then
        if [[ -z $all_health ]];then
            all_health="\"disk_check_result\":$hp_controller_info"
        else
            all_health="$all_health,\"disk_check_result\":$hp_controller_info"
        fi
    fi
    if [[ ! -z $adpt_check_result ]];then
        if [[ -z $all_health ]];then
            all_health="\"disk_check_result\":$adpt_check_result"
        else
            all_health="$all_health,\"disk_check_result\":$adpt_check_result"
        fi
    fi
    if [[ ! -z $hw_check_result ]];then
        if [[ -z $all_health ]];then
            all_health="\"disk_check_result\":$hw_check_result"
        else
            all_health="$all_health,\"hardware_error\":$hw_check_result"
        fi
    fi

    #update 
    if [ $diskError = "true" ] && [ -z "$error_summary" ]; then
         error_summary="Unable to obtain error details"
         if [ $failedDisk = "Unidentified" ]; then
              all_devices=`echo "{$all_health}" | jq . | grep Model | cut -d: -f2 | cut -d\" -f2 | wc -l`
              uniq_devices=`echo "{$all_health}" | jq . | grep Model | cut -d: -f2 | cut -d\" -f2 | uniq | wc -l`

              if [ $all_devices -ge 2 ] && [ $uniq_devices -eq 1 ]; then
                  deviceModel=`echo "{$all_health}" | jq . | grep Model | cut -d: -f2 | cut -d\" -f2 | uniq`
                  deviceSerial="unknown"
                  deviceName="unknown"
                  failedDisk="Device: $deviceName, Model: $deviceModel (extrapolated), SerialNumber: $deviceSerial"
              fi
         fi
    fi

    if [[ ! -z $error_summary ]];then
        # error_summary="$(sed s/\"/\'/g <<<$error_summary)"
        if [[ -z $all_health ]];then
            all_health="\"disk_check_result\":[$error_summary],\"failed_disk_info\":\"$failedDisk\""
        else
            all_health="$all_health,\"disk_error_detail\":[$error_summary],\"failed_disk_info\":\"$failedDisk\""
        fi
    fi

    if [[ -z $all_health ]];then
        all_health="\"version\":\"$hw_validation_version\""
    else
        all_health="$all_health,\"version\":\"$hw_validation_version\""
    fi
    
    echo "{$all_health}"
    rm -rf  /tmp/diskHealthChecklock.log
    
}


main
