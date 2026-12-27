#!/bin/bash

echo 'start to do nvme disk check'
apt-get --assume-yes install nvme-cli
failure=""
RESULT=`nvme list|grep "ERRORMOD" |sed -e 's/[[:space:]]\{1,\}/ /g'|cut -d ' ' -f 1,2`
if [ ! -z "$RESULT" ]; then
	var=$(echo "${RESULT[*]}"| tr '\n' ';' )
	failure="ERRORMOD detected on $var"
fi

if [ -n "$failure" ]; then	
	echo "{\"nvme test result\":\"nvme test failed. command 'nvme list', $failure\"}"
else
	echo "{\"nvme test result\":\"passed\"}"
fi

echo 'nvme test complete.'