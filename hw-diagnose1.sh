#!/bin/bash
COMMAND=$1
MODE=$2
parent_path=$( cd "$(dirname "${BASH_SOURCE[0]}")" ; pwd -P )
JOB_FILE="${parent_path}/runjobid"
name=`basename "$0"`

function Run() {
  echo "execute work path is $parent_path"

  if [ "$MODE" == "clean" ]; then
	  echo "executing clean script as requested $parent_path/provision/clean.sh"
	  chmod +x "$parent_path/provision/clean.sh"
	  timeout 5 "$parent_path/provision/clean.sh"
  fi

  if [ "$MODE" != "preserve" ] && [ "$MODE" != "extended" ]; then
	  echo "executing raid auto fix script $parent_path/disk/raidautofix/raidautofix.sh"
	  chmod +x "$parent_path/disk/raidautofix/raidautofix.sh"
	  timeout 600 "$parent_path/disk/raidautofix/raidautofix.sh"
  fi

  echo "executing gpu health check script $parent_path/gpu/gpuHealthCheck.sh"
  chmod +x "$parent_path/gpu/gpuHealthCheck.sh"
  timeout 660 "$parent_path/gpu/gpuHealthCheck.sh"

  echo "executing nic health check script $parent_path/nic/nicTest.sh"
  chmod +x "$parent_path/nic/nicTest.sh"
  timeout 180 "$parent_path/nic/nicTest.sh"

  pkill -9 cpu_linpack_test
  echo "executing cpu linpack test script $parent_path/cpu/linpack/cpu_linpack_test.sh"
  chmod +x "$parent_path/cpu/linpack/cpu_linpack_test.sh"
  "$parent_path/cpu/linpack/cpu_linpack_test.sh"

  pkill -9 memtester
  sleep 10
  echo "executing memory test script1 $parent_path/memory/memtester/memtest.sh"
  chmod +x "$parent_path/memory/memtester/memtest.sh"
  if [ "$MODE" != "extended" ]; then
    "$parent_path/memory/memtester/memtest.sh"
  else
    echo "executing in extended mode to last 10 hours.."
    "$parent_path/memory/memtester/memtest.sh" 36000
  fi

  pkill -9 stressapptest
  sleep 10
  echo "executing memory test script2 $parent_path/memory/stressapptest/stresstest.sh"
  chmod +x "$parent_path/memory/stressapptest/stresstest.sh"
  if [ "$MODE" != "extended" ]; then
    "$parent_path/memory/stressapptest/stresstest.sh"
  else
    echo "executing in extended mode to last 10 hours.."
    "$parent_path/memory/stressapptest/stresstest.sh" 36000
  fi

  sleep 10

  echo "executing disk smart check script $parent_path/disk/smartd/diskHealthcheck.sh"
  chmod +x "$parent_path/disk/diskHealthcheck.sh"
  "$parent_path/disk/diskHealthcheck.sh"

  echo "executing nvme disk check script $parent_path/disk/nvme/nvmetest.sh"
  chmod +x "$parent_path/disk/nvme/nvmetest.sh"
  timeout 15 "$parent_path/disk/nvme/nvmetest.sh"

  echo "executing disk read write test script $parent_path/disk/rwtest/disk_rw_test.sh"
  chmod +x "$parent_path/disk/rwtest/disk_rw_test.sh"
  "$parent_path/disk/rwtest/disk_rw_test.sh"





}

function Check {
  echo "check running status"
  runID=`pgrep -f "$name run"`
  #if [ ! -z $runID ]; then
  #  echo $runID > $JOB_FILE
  #fi
  #echo $runID
  JOB=`cat $JOB_FILE`
  #echo $JOB
  STATUS_FILE="${parent_path}/jobstatus.${JOB}"

  if [ ! -z "$runID" ]; then
    echo "{\"status\":\"running\",\"jobid\":\"${JOB}\"}"
	exit
  fi

  if [ -f $STATUS_FILE ]; then
    result=`cat $STATUS_FILE`
    echo "{\"status\":\"completed\",\"jobid\":\"${JOB}\",\"result\":\"${result}\"}"
  else
	echo "{\"status\":\"not started\",\"jobid\":\"\"}"
  fi

}

function clearMem() {
  echo "executing clear mem log script $parent_path/memory/ipmitool/clear-mem.sh"
  chmod +x "$parent_path/memory/ipmitool/clear-mem.sh"
  "$parent_path/memory/ipmitool/clear-mem.sh"
}

function RunIgnore(){
    clearMem
    Run
}


case "$COMMAND" in
    check)
        Check
		exit
        ;;
    run)
        runID=($(ps aux |grep "$name run" |grep -v "grep" |grep -v "screen"|grep -v "SCREEN" |awk "{ print \$2 }"))
        if (( ${#runID[@]} == 2 )); then
		  echo "removing old test result log..."
		  rm -f "${parent_path}"/jobstatus.*
		  rm -f "${parent_path}"/runjobid
		  rm -f "${parent_path}"/*.txt
		  echo "kicking off new run with id $runID..."
		  echo $runID > $JOB_FILE
		  STATUS_FILE="${parent_path}/jobstatus.${runID}"
		  echo "log file is $STATUS_FILE"
          Run 2>&1 | tee $STATUS_FILE
		else
		  echo "a process is already running..."
		fi
		exit
        ;;
    runignore)
		clearMem
        runID=`pgrep -f "$name run"`
		if (( $(grep -c . <<<"$runID") == 1 )); then
		  echo "removing old test result log..."
		  rm -f "${parent_path}"/jobstatus.*
		  rm -f "${parent_path}"/runjobid
		  rm -f "${parent_path}"/*.txt
		  echo "kicking off new run with id $runID..."
		  echo $runID > $JOB_FILE
		  STATUS_FILE="${parent_path}/jobstatus.${runID}"
		  echo "log file is $STATUS_FILE"
          Run 2>&1 | tee $STATUS_FILE
		else
		  echo "a process is already running..."
		fi
		exit
        ;;
    *)
        echo "[Failure]Invalid command $COMMAND"
        exit 5
        ;;
esac

