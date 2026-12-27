#!/bin/bash

modelkey="SYS-420GP SYS-4029GP SYS-821GE-TNHR"
MODEL=`facter productname`

echo 'start to do gpu check'
failure=""

for key in $modelkey; do
	if [[ "$MODEL" == *"$key"* ]];then
      rmmod nouveau
      apt install s3cmd -y
      parent_path=$( cd "$(dirname "${BASH_SOURCE[0]}")" ; pwd -P )
      cp -f "$parent_path/s3cfg" /root/.s3cfg
      s3cmd get s3://spark3/hermes-rno/nv:dcgm/cuda_12.2.2_535.104.05_linux.run
      s3cmd get s3://spark3/hermes-rno/nv:dcgm/NVIDIA-Linux-x86_64-535.183.06.run
      s3cmd get s3://spark3/hermes-rno/nv:dcgm/datacenter-gpu-manager_3.2.5_amd64.deb
      s3cmd get s3://spark3/hermes-rno/nv:dcgm/nvidia-fabricmanager-535_535.104.05-1_amd64.deb
      chmod +x cuda_12.2.2_535.104.05_linux.run
      chmod +x NVIDIA-Linux-x86_64-535.183.06.run
      ./cuda_12.2.2_535.104.05_linux.run --extract=/root/gpu
      NVIDIA_INSTALL_DIR_CONTAINER="${NVIDIA_INSTALL_DIR_CONTAINER:-/usr/lib/nvidia}"
      KERNEL_SRC_DIR="/usr/src/$(ls /usr/src |grep 'generic')"
      echo "${NVIDIA_INSTALL_DIR_CONTAINER}/lib64" > /etc/ld.so.conf.d/nvidia.conf
      ldconfig

      /root/gpu/NVIDIA-Linux*.run \
      --kernel-source-path="${KERNEL_SRC_DIR}" \
      --utility-prefix="${NVIDIA_INSTALL_DIR_CONTAINER}" \
      --utility-libdir="lib64" \
      --opengl-prefix="${NVIDIA_INSTALL_DIR_CONTAINER}" \
      --opengl-libdir="lib64" \
      --no-install-compat32-libs \
      --silent \
      --accept-license
      
      export PATH="${NVIDIA_INSTALL_DIR_CONTAINER}/bin":$PATH
      export  LD_LIBRARY_PATH="${NVIDIA_INSTALL_DIR_CONTAINER}/lib64"


      dpkg -i nvidia-fabricmanager-535_535.104.05-1_amd64.deb
      service nvidia-fabricmanager start
      dpkg -i datacenter-gpu-manager_3.2.5_amd64.deb 

      ./NVIDIA-Linux-x86_64-535.183.06.run -s

      RESULT=`nvidia-smi|grep "insufficiently powered"`
      if [ ! -z "$RESULT" ]; then
         failure="Insufficiently powered detected;"
      fi

      RESULT=`nvidia-smi|grep "infoROM is corrupted"| sed -e "s/WARNING: //"`
      if [ ! -z "$RESULT" ]; then
         failure="$failure $RESULT"
      fi

      nvidia-smi -r

      names=$(nvidia-smi |grep 'Tesla\|A100' |cut -d "|" -f 4 | sed -e 's/[[:space:]]//g')
      i=0;
      while read n; do 
         echo "GPU index $i Uncorr. ECC = $n"          
         if [ ! -z "$n" ] && [ "$n" != "0" ] && [ "$n" != "On" ]; then
            failure="$failure GPU index $i Uncorr ECC detected;"
         fi           
         i=$(($i+1)); 
      done <<< "$names"

      ##for (( c=0; c<20; c++ ))
      ##do  
      ##   RESULT=`nvidia-smi -i $c|grep 'Tesla\|A100' |cut -d "|" -f 4 | sed -e 's/[[:space:]]//g'`
      ##   if [ ! -z "$RESULT" ] && [ "$RESULT" != "0" ] && [ "$RESULT" != "On" ]; then
      ##      failure="$failure GPU index $c Uncorr ECC detected;"
      ##   fi
      ##done

      wisbcount=`lspci |grep -i nvidia |grep -i 'A100\|Tesla'|wc -l`
      wiricount=`nvidia-smi |grep 'Tesla\|A100' |wc -l`
      if [ "$wisbcount" -gt "$wiricount" ] && [ "$wisbcount" -gt "0" ]; then
         failure="$failure GPU card number mismatch: 'lspci |grep -i nvidia' returns $wisbcount but 'nvidia-smi' only list $wiricount, missed ones could be broken;"
      fi

      RESULT=`timeout 60 dcgmi diag -r pcie |grep 'Fail - GPUs:'| sed -e 's/|//g'`
      if [ ! -z "$RESULT" ] && [ "$RESULT" != "0" ]; then
         failure="$failure GPU NVLink test failure detected: $RESULT;"
      fi

      

      if [ -n "$failure" ]; then	
         echo "{\"gpu test result\":\"gpu test failed. command 'nvidia-smi; dcgmi diag -r pcie; lspci |grep -i nvidia', $failure\"}"
      else
         echo "{\"gpu test result\":\"passed\"}"
      fi

      echo 'gpu test complete.'

	fi
done


