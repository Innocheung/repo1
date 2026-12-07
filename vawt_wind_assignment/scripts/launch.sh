#!/bin/bash
cd "$(dirname "$0")"
for U in 3 4 5 6; do OMP_NUM_THREADS=1 nohup python3 -I vawt2d.py $U 9.0 64 case_U$U 3 20 0 0.33 6.0 > case_U$U.log 2>&1 & done
