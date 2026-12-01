#!/bin/bash -l
set -uo pipefail
module purge; module use /cluster/projects/nn2993k/timith/sw/modules; module load nextsimdg
export IFS_TOPAZ5_DATA=/cluster/work/projects/nn2993k/timith/edito-nextsim/ifs-topaz5-10km-disktest
cd /cluster/projects/nn2993k/timith/edito-nextsimdg/ifs-topaz5-10km
d=$IFS_TOPAZ5_DATA/2026-11-29; mkdir -p $d
log=slurm/logs/disktest-$SLURM_JOB_ID.csv
echo "time,step,data_bytes,tmp_bytes,cache_bytes" > $log
step=start
( while true; do echo "$(date +%s),$(cat $d/.step 2>/dev/null),$(du -sb $d | cut -f1),$(du -sb ${TMPDIR:-/tmp} 2>/dev/null | cut -f1),$(du -sb ~/.cache 2>/dev/null | cut -f1)" >> $log; sleep 2; done ) &
for s in topaz5 ifs; do
  echo $s > $d/.step
  /usr/bin/time -f "$s wall %e s, maxrss %M KB" python prep_$s.py --start 2026-11-29 --days 10
  ls -la $d $d/raw
done
sleep 3; kill %1
