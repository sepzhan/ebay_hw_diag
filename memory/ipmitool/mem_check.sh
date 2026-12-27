#!/bin/bash

uecc_mem=`ipmitool sel elist | grep "Memory" | grep "Uncorrectable ECC"`
if [ $? -ne 0 ]; then
    echo "{\"mem_error\":false}"
    exit 0
else
    decode=`dmidecode -t 17`
    echo "{\"mem_error\":true,\"mem_check_result\":\"$uecc_mem\",\"decode\":\"$decode\"}"
    exit 1
fi
