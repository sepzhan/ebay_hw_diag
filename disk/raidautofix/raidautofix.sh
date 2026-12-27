#!/bin/bash
shopt -s nocasematch
key1=(bad)
key2=Offline
modelkey="D51PH-1ULH DCS7200I T41S-2U"
MODEL=`facter productname`
changed=0

if [[ ! -z `lspci | grep -i 'megaraid'` ]];then	
	#/usr/sbin/megacli -CfgClr -aAll
	#/usr/sbin/megacli -CfgForeign -Clear -aALL

	/usr/sbin/megacli -PDList -aALL | egrep 'Firmware state|Enclosure Device ID|Slot Number' > ./checkbad
	cat ./checkbad | while read -r Enclosure; do
			read -r Slot
			read -r State
			s=`echo $State | cut -d ':' -f 2 | tr -d [:space:]`            
			if [[ "$s" == *"$key1"* ]];then
			  changed=1
			  en=`echo $Enclosure | cut -d ':' -f 2 | tr -d [:space:]`
			  sl=`echo $Slot | cut -d ':' -f 2 | tr -d [:space:]`
			  /usr/sbin/megacli -PDMakeGood -PhysDrv[$en:$sl] -aALL
			fi
	done
	rm -f ./checkbad

	/usr/sbin/megacli -PDList -aALL | egrep 'Firmware state|Enclosure Device ID|Slot Number' > ./checkoffline
	cat ./checkoffline | while read -r Enclosure; do
			read -r Slot
			read -r State
			s=`echo $State | cut -d ':' -f 2 | tr -d [:space:]`
			if [[ "$s" == *"$key2"* ]];then
			  changed=1
			  en=`echo $Enclosure | cut -d ':' -f 2 | tr -d [:space:]`
			  sl=`echo $Slot | cut -d ':' -f 2 | tr -d [:space:]`
			  /usr/sbin/megacli -PDOnline -PhysDrv[$en:$sl] -aALL
			fi			
	done
	rm -f ./checkoffline
	
fi


for key in $modelkey; do
	if [[ "$MODEL" == *"$key"* ]];then
		if [[ "$MODEL" == *"DCS7200I"* ]];then			
			if [ `/usr/sbin/megacli -PDList -aALL | egrep 'Slot Number' |wc -l` -eq 4 ]; then			
				/var/www/minios/local/raid_reconfig.sh raid10
			else
				/var/www/minios/local/raid_reconfig.sh raid0_jbod
			fi
		elif [[ "$MODEL" == *"T41S-2U"* ]];then			
			if [ `/usr/sbin/megacli -PDList -aALL | egrep 'Slot Number' |wc -l` -eq 4 ]; then			
				/var/www/minios/local/raid_reconfig.sh raid10
			elif [ `/usr/sbin/megacli -PDList -aALL | egrep 'Slot Number' |wc -l` -eq 3 ]; then
				/var/www/minios/local/raid_reconfig.sh raid0
			fi
		else
		    /usr/sbin/megacli -AdpBIOS -DsblAutoSelectBootLd -aALL
			/var/www/minios/local/raid_reconfig.sh raid0_jbod
		fi
	fi
done

