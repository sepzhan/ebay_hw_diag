#!/bin/bash
set -o xtrace
dd if=/dev/zero of="$1" bs="$2" count="$3" conv=noerror,fsync