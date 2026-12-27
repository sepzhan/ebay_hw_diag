#!/bin/bash
echo "start to run linpack flops score. it will complete in 10 minutes."
parent_path=$( cd "$(dirname "${BASH_SOURCE[0]}")" ; pwd -P )
chmod +x "$parent_path/xlinpack_xeon64"
linpack_score=`timeout 600 "$parent_path/xlinpack_xeon64" -i "$parent_path/input.txt"  | grep -A 3 "Performance Summary" | awk '{for(i=1;i<=NF;i++){ if($i=="Average"){getline;print $i;}}}'` 
echo "{\"linpack_score\":\"$linpack_score\"}"
exit 0