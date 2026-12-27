#!/bin/bash
if [[ "$1" > 0 ]]; then
TIME_OUT=$1
else
TIME_OUT=900
fi
echo 'timeout is '$TIME_OUT' seconds'
apt-get install memtester
RAM_FREE=`awk '/MemFree:/ { printf "%d", $2/1024 }' /proc/meminfo`
CORE_SIZE=`grep -c ^processor /proc/cpuinfo`
RAM_SIZE=$((RAM_FREE/CORE_SIZE*98/100))
echo 'open '$CORE_SIZE' runners to run "memtester '$RAM_SIZE'M"'
for (( c=1; c<=$CORE_SIZE; c++ ))
do  
   timeout $TIME_OUT bash -c 'date; memtester '$RAM_SIZE'M; date'>$c.txt &
done
echo 'kicked off all runners, waiting '$TIME_OUT' seconds to complete.'
sleep $TIME_OUT