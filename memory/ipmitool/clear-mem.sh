#!/bin/bash


uecc_mem=`ipmitool sel elist | grep "Memory" | grep "Uncorrectable ECC"`
if [ $? -ne 0 ]; then
    echo 'no uncorrectable ecc error, exiting'
    exit 0
else
    echo 'ipmitool sel clear'
    ipmitool sel clear
    exit 0
fi
