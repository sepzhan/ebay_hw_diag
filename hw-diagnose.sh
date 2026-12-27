#!/bin/bash
set -o pipefail
shopt -s nocasematch

COMMAND=$1
MODE=$2
parent_path=$( cd "$(dirname "${BASH_SOURCE[0]}")" ; pwd -P )
JOB_FILE="${parent_path}/runjobid"
LOG_FILE="${parent_path}/hw_validation_results.log"
name=`basename "$0"`

function Run() {
  echo "execute work path is $parent_path" | tee -a "$LOG_FILE"

  if [ "$MODE" == "clean" ]; then
	  echo "[START_CLEAN]" | tee -a "$LOG_FILE"
	  echo "executing clean script as requested $parent_path/provision/clean.sh" | tee -a "$LOG_FILE"
	  chmod +x "$parent_path/provision/clean.sh"
	  timeout 5 "$parent_path/provision/clean.sh" 2>&1 | tee -a "$LOG_FILE"
	  echo "[END_CLEAN]" | tee -a "$LOG_FILE"
  fi

  if [ "$MODE" != "preserve" ] && [ "$MODE" != "extended" ]; then
	  echo "[START_RAID_AUTOFIX]" | tee -a "$LOG_FILE"
	  echo "executing raid auto fix script $parent_path/disk/raidautofix/raidautofix.sh" | tee -a "$LOG_FILE"
	  chmod +x "$parent_path/disk/raidautofix/raidautofix.sh"
	  timeout 600 "$parent_path/disk/raidautofix/raidautofix.sh" 2>&1 | tee -a "$LOG_FILE"
	  echo "[END_RAID_AUTOFIX]" | tee -a "$LOG_FILE"
  fi

  echo "[START_GPU_HEALTHCHECK]" | tee -a "$LOG_FILE"
  echo "executing gpu health check script $parent_path/gpu/gpuHealthCheck.sh" | tee -a "$LOG_FILE"
  chmod +x "$parent_path/gpu/gpuHealthCheck.sh"
  timeout 660 "$parent_path/gpu/gpuHealthCheck.sh" 2>&1 | tee -a "$LOG_FILE"
  echo "[END_GPU_HEALTHCHECK]" | tee -a "$LOG_FILE"

  echo "[START_NIC_TEST]" | tee -a "$LOG_FILE"
  echo "executing nic health check script $parent_path/nic/nicTest.sh" | tee -a "$LOG_FILE"
  chmod +x "$parent_path/nic/nicTest.sh"
  timeout 180 "$parent_path/nic/nicTest.sh" 2>&1 | tee -a "$LOG_FILE"
  echo "[END_NIC_TEST]" | tee -a "$LOG_FILE"

  pkill -9 cpu_linpack_test || true
  echo "[START_CPU_LINPACK_TEST]" | tee -a "$LOG_FILE"
  echo "executing cpu linpack test script $parent_path/cpu/linpack/cpu_linpack_test.sh" | tee -a "$LOG_FILE"
  chmod +x "$parent_path/cpu/linpack/cpu_linpack_test.sh"
  "$parent_path/cpu/linpack/cpu_linpack_test.sh" 2>&1 | tee -a "$LOG_FILE"
  echo "[END_CPU_LINPACK_TEST]" | tee -a "$LOG_FILE"

  pkill -9 memtester || true
  sleep 10
  echo "[START_MEMORY_TEST]" | tee -a "$LOG_FILE"
  echo "executing memory test script1 $parent_path/memory/memtester/memtest.sh" | tee -a "$LOG_FILE"
  chmod +x "$parent_path/memory/memtester/memtest.sh"
  if [ "$MODE" != "extended" ]; then
    "$parent_path/memory/memtester/memtest.sh" 2>&1 | tee -a "$LOG_FILE"
  else
    echo "executing in extended mode to last 10 hours.." | tee -a "$LOG_FILE"
    "$parent_path/memory/memtester/memtest.sh" 36000 2>&1 | tee -a "$LOG_FILE"
  fi
  echo "[END_MEMORY_TEST]" | tee -a "$LOG_FILE"

  pkill -9 stressapptest || true
  sleep 10
  echo "[START_MEMORY_STRESS_TEST]" | tee -a "$LOG_FILE"
  echo "executing memory test script2 $parent_path/memory/stressapptest/stresstest.sh" | tee -a "$LOG_FILE"
  chmod +x "$parent_path/memory/stressapptest/stresstest.sh"
  if [ "$MODE" != "extended" ]; then
    "$parent_path/memory/stressapptest/stresstest.sh" 2>&1 | tee -a "$LOG_FILE"
  else
    echo "executing in extended mode to last 10 hours.." | tee -a "$LOG_FILE"
    "$parent_path/memory/stressapptest/stresstest.sh" 36000 2>&1 | tee -a "$LOG_FILE"
  fi
  echo "[END_MEMORY_STRESS_TEST]" | tee -a "$LOG_FILE"

  sleep 10

  echo "[START_DISK_HEALTHCHECK]" | tee -a "$LOG_FILE"
  echo "executing disk smart check script $parent_path/disk/diskHealthcheck.sh" | tee -a "$LOG_FILE"
  chmod +x "$parent_path/disk/diskHealthcheck.sh"
  "$parent_path/disk/diskHealthcheck.sh" 2>&1 | tee -a "$LOG_FILE"
  echo "[END_DISK_HEALTHCHECK]" | tee -a "$LOG_FILE"

  echo "[START_NVME_TEST]" | tee -a "$LOG_FILE"
  echo "executing nvme disk check script $parent_path/disk/nvme/nvmetest.sh" | tee -a "$LOG_FILE"
  chmod +x "$parent_path/disk/nvme/nvmetest.sh"
  timeout 15 "$parent_path/disk/nvme/nvmetest.sh" 2>&1 | tee -a "$LOG_FILE"
  echo "[END_NVME_TEST]" | tee -a "$LOG_FILE"

  echo "[START_DISK_RW_TEST]" | tee -a "$LOG_FILE"
  echo "executing disk read write test script $parent_path/disk/rwtest/disk_rw_test.sh" | tee -a "$LOG_FILE"
  chmod +x "$parent_path/disk/rwtest/disk_rw_test.sh"
  "$parent_path/disk/rwtest/disk_rw_test.sh" 2>&1 | tee -a "$LOG_FILE"
  echo "[END_DISK_RW_TEST]" | tee -a "$LOG_FILE"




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
  echo "[START_CLEAR_MEM]" | tee -a "$LOG_FILE"
  echo "executing clear mem log script $parent_path/memory/ipmitool/clear-mem.sh" | tee -a "$LOG_FILE"
  chmod +x "$parent_path/memory/ipmitool/clear-mem.sh"
  "$parent_path/memory/ipmitool/clear-mem.sh" 2>&1 | tee -a "$LOG_FILE"
  echo "[END_CLEAR_MEM]" | tee -a "$LOG_FILE"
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
		  echo "removing old test result log..." | tee -a "$LOG_FILE"
		  rm -f "${parent_path}"/jobstatus.* 
		  rm -f "${parent_path}"/runjobid
		  rm -f "${parent_path}"/*.txt
		  echo "kicking off new run with id $runID..." | tee -a "$LOG_FILE"
		  echo $runID > $JOB_FILE
		  STATUS_FILE="${parent_path}/jobstatus.${runID}"	
		  echo "log file is $STATUS_FILE" | tee -a "$LOG_FILE"
          Run 2>&1 | tee $STATUS_FILE
		else
		  echo "a process is already running..." | tee -a "$LOG_FILE"
		fi
		exit
        ;;
    runignore)
		clearMem
        runID=`pgrep -f "$name run"`			
		if (( $(grep -c . <<<"$runID") == 1 )); then				  		 
		  echo "removing old test result log..." | tee -a "$LOG_FILE"
		  rm -f "${parent_path}"/jobstatus.* 
		  rm -f "${parent_path}"/runjobid
		  rm -f "${parent_path}"/*.txt
		  echo "kicking off new run with id $runID..." | tee -a "$LOG_FILE"
		  echo $runID > $JOB_FILE
		  STATUS_FILE="${parent_path}/jobstatus.${runID}"	
		  echo "log file is $STATUS_FILE" | tee -a "$LOG_FILE"
          Run 2>&1 | tee $STATUS_FILE
		else
		  echo "a process is already running..." | tee -a "$LOG_FILE"
		fi
		exit
        ;;
    *)
        echo "[Failure]Invalid command $COMMAND" | tee -a "$LOG_FILE"
        exit 5
        ;;
esac

