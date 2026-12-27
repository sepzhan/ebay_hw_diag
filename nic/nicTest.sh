#!/bin/bash
LIST="iperf nmap bc stress fio ethtool stressapptest lvm2"
export DEBIAN_FRONTEND=noninteractive
for PKG in $LIST; do
	dpkg -s $PKG > /dev/null 2>&1
	if [ $? -ne 0 ]; then
		echo "Installing missing $PKG package..."
		apt-get install -y $PKG > /dev/null 2>&1
	fi
done

PATH=$PATH:/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
LOG_DIR=/var/www
[ -d $LOG_DIR ] || LOG_DIR=`dirname $0`
LOCK=$LOG_DIR/hw-tests.lock
INSTALLSVC_URL=${INSTALLSVC_URL:-http://installsvc.vip.ebay.com}
WARNING=no
NUM_ERRORS=0
# how much of network traffic to send using iperf
NET_SIZE=100M
PORT=5200
# IPMI events to ignore
IGNORE="Log area reset|SEL has no entries|System boot|Power off/down|Drive Present|System Firmware Progress Progress|OS Boot|Power Button pressed|Management Subsystem Health|System ACPI Power State|FRU State|Unknown"
# number of FIO workers ~= number of VMs per system
FIO_NUM=6
# maximum time FIO should run for (in seconds)
FIO_TIME=900

CPU_COUNT=`nproc`
echo "CPU_COUNT>>>$CPU_COUNT"
MEMORY_KB=`awk '/MemTotal:/ {print $2}' /proc/meminfo`
echo "MEMORY_KB>>>$MEMORY_KB"
NIC=`ip r | awk -Fdev '/default/ {print $NF}' | awk '{print $1}' | uniq`
echo "NIC>>>$NIC"
NETWORK=`ip addr show dev $NIC | awk '/inet/&&!/inet6/ {print $2}'`
echo "NETWORK>>>$NETWORK"
MY_IP=${NETWORK%/*}
echo "MY_IP>>>$MY_IP"

LOG=$LOG_DIR/`basename $0`.nmap.results
echo "LOG>>>$LOG"
MAX=`ethtool $NIC | awk '/Speed:/ {print $NF}' | sed 's|Mb/s||g'`
MAX=${MAX:-`ethtool $NIC| awk '/Speed:/ {print $NF}' | sed 's|Mb/s||g'`}
echo "MAX>>>$MAX"

network_test () {
failure=""
RXSTATUS1=`ifconfig $NIC |grep "RX errors"`
echo "RX original status: $RXSTATUS1"
TXSTATUS1=`ifconfig $NIC |grep "TX errors"`
echo "TX original status: $TXSTATUS1"
LOG=$LOG_DIR/`basename $0`.iperf.$TARGET.results
FQDN=`host $TARGET | awk '!/;/&&!/not found/&&/address/||/pointer/&&!/alias/ {print $NF}'`
echo -n "Testing network bandwidth between this host and $FQDN ($TARGET): "
echo "timeout 60 iperf -c $TARGET -p $PORT -n $NET_SIZE -P $CPU_COUNT"
timeout 60 iperf -c $TARGET -p $PORT -n $NET_SIZE -P $CPU_COUNT > $LOG 2>&1
UNIT=`awk '/\[SUM\]/ {print $NF}' $LOG`
REAL=`awk '/\[SUM\]/ {print $(NF-1)}' $LOG`
if [ $REAL ] && [ $UNIT ]; then
	if [ "$UNIT" = "Gbits/sec" ]; then
		REAL=`echo "$REAL*1024" | bc -l`
	fi
	# fail we get less than 50% of what we supposed to get on our NIC
	RESULT=`echo "($REAL / $MAX) > .4" | bc -l`
	if [ $RESULT -ne 1 ]; then
		echo "FAIL"
		NUM_ERRORS=`expr $NUM_ERRORS + 1`
		failure="Network bandwidth test between this host and $FQDN failed. expected is `echo "scale=2; $MAX * .7 / 1024" | bc -l` $UNIT but real is `grep "\[SUM\]" $LOG`"
	else
		echo "PASS"
	fi
	echo "Test summary: `grep "\[SUM\]" $LOG`"
	if [ "$UNIT" = "Gbits/sec" ]; then
		echo "Expected at least `echo "scale=2; $MAX * .5 / 1024" | bc -l` $UNIT" | tee -a $LOG
	else
		echo "Expected at least `echo "scale=2; $MAX * .5" | bc -l` $UNIT" | tee -a $LOG
	fi
	echo "Current NIC stats:" >> $LOG
	ip -s -s link >> $LOG
else
	echo "ERROR"
fi

> $LOG

IPERF_SERVER=slcreparo-mfjt7-tess0040.stratus.slc.ebay.com
echo -n "Testing network bidirectional bandwidth between this host and $IPERF_SERVER: "
echo "timeout 60 iperf -c $IPERF_SERVER -p 5201 -d -n $NET_SIZE -P $CPU_COUNT"
timeout 60 iperf -c $IPERF_SERVER -p 5201 -d -n $NET_SIZE -P $CPU_COUNT > $LOG 2>&1
UNIT=`awk '/\[SUM\]/ {print $NF}' $LOG`
REAL=`awk '/\[SUM\]/ {print $(NF-1)}' $LOG`
if [ $REAL ] && [ $UNIT ]; then	
	printf "\nTest summary: `grep "\[SUM\]" $LOG`\n"	
	echo "Current NIC stats:" >> $LOG
	ip -s -s link >> $LOG
else
	echo "ERROR"
fi
RXSTATUS2=`ifconfig $NIC |grep "RX errors"`
TXSTATUS2=`ifconfig $NIC |grep "TX errors"`
if [ "$RXSTATUS1" = "$RXSTATUS2" ]; then
	echo "RX status check PASS"
else	
	echo "RX status check FAIL > $RXSTATUS2"
	failure="$failure 'ifconfig $NIC' check failed. RX status changed from '$RXSTATUS1' to '$RXSTATUS2' after iperf testing."
fi
if [ "$TXSTATUS1" = "$TXSTATUS2" ]; then
	echo "TX status check PASS"
else	
	echo "TX status check FAIL > $TXSTATUS2"
	failure="$failure 'ifconfig $NIC' check failed. TX status changed from '$TXSTATUS1' to '$TXSTATUS2' after iperf testing."
fi

if [ -n "$failure" ]; then	
	echo "{\"nic test result\":\"nic test failed. $failure\"}"
else
	echo "{\"nic test result\":\"passed\"}"
fi

}

echo "Discovering my neighbors to run iperf test against..."
echo "nmap -sS -p $PORT -oG $LOG --open $NETWORK > /dev/null"
nmap -sS -p $PORT -oG $LOG --open $NETWORK > /dev/null
echo "awk '/Ports: $PORT\/open/ {print $2}' $LOG | grep -v $MY_IP | sort -u | head -1"
TARGET=`awk '/Ports: $PORT\/open/ {print $2}' $LOG | grep -v $MY_IP | sort -u | head -1`
echo "TARGET>>>$TARGET"
if [ -n "$TARGET" ]; then
	network_test $TARGET
else
	echo "WARNING! Testing network bandwidth between this host and a neighbor:		NO TARGET FOUND"
	WARNING=yes
	TARGET=""
	VIP=`sed -e 's|http://||g' -e 's|https://||g' <<< $INSTALLSVC_URL | awk -F/ '{print $1}'`
	TARGET=`host $VIP | awk '!/;/&&!/not found/&&/address/||/pointer/&&!/alias/ {print $NF}'`
	echo "TARGET>>>$TARGET"
	if [ -n "$TARGET" ]; then
		network_test $TARGET
	fi
fi