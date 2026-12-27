#!/bin/bash
if [[ "$1" > 0 ]]; then
TIME_OUT=$1
else
TIME_OUT=600
fi
echo 'timeout is '$TIME_OUT' seconds'
apt-get --assume-yes install stressapptest
stressapptest -s $TIME_OUT -W --pause_delay 1000000000