#!/bin/bash
if [[ "$1" > 0 ]]; then
    COUNT=$1
else
    COUNT=1400
fi
if [ ! -z "$2" ]; then
    FILE=$2
else
    FILE="hw-diag/jobstatus.*"
fi

echo 'loop count is '$COUNT''
for (( c=1; c<=$COUNT; c++ ))
do
  echo “================ $c ================= start”
  cat /var/www/minios/local/$FILE
  sleep 60
done
