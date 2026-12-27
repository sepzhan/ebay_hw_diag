#!/bin/bash
#apt-get install -y screen
#echo "start to clean mbr"
#lsblk -o name,type,size |grep disk|grep -v md |grep -v mapper |awk '{print $1}' | while read disk; do
#    screen -S "DDTEST_$disk" -d -m bash -c "timeout 5 dd if=/dev/zero of=/dev/$disk bs=440 count=1 conv=fsync"
#done

echo "start to clean raid events log"
storcli_cmd=`which storcli 2>/dev/null`
if [[ -z $storcli_cmd ]]; then
    storcli_cmd=`which storcli64 2>/dev/null`
fi
if [[ ! -x $storcli_cmd ]]; then
    echo "no storcli_cmd detected"
    return
fi
sudo $storcli_cmd /cALL delete events

