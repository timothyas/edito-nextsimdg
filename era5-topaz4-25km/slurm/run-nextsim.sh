#!/usr/bin/env bash
#
# Render config_era5_topaz4.cfg.in for one start date and run neXtSIM-DG in a fresh run
# directory. Called by 02-run-cpu.slurm and 03-run-gpu.slurm.
#
#   run-nextsim.sh <cpu|gpu> <start YYYY-MM-DD> [days]
#
set -euo pipefail
target=$1 start=$2 days=${3:-10}
here="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
data="${ERA5_TOPAZ4_DATA:-/cluster/work/projects/nn2993k/timith/edito-nextsim/era5-topaz4-25km}/$start"
first=$(date -u -d "$start - 1 day" +%F)
last=$(date -u -d "$start + $((days + 1)) days" +%F)
stop=$(date -u -d "$start + $days days" +%F)

run_dir="$data/run-$target-${SLURM_JOB_ID:-$$}"
mkdir -p "$run_dir"
sed -e "s#@INIT_FILE@#$data/init_25km_NH_border_$start.nc#" \
    -e "s#@START@#$start#g" -e "s#@STOP@#$stop#" \
    -e "s#@ERA5_FILE@#$data/ERA5_${first}_${last}.nc#" \
    -e "s#@TOPAZ4_FILE@#$data/TOPAZ4_${first}_${last}.nc#" \
    "$here/config_era5_topaz4.cfg.in" > "$run_dir/config.cfg"
cd "$run_dir"
echo ">> $target run $start + $days days in $run_dir"

if [ "$target" = cpu ]; then
    time srun "$NEXTSIMDG_CPU_BUILD/nextsim" --config-file config.cfg
else
    time srun apptainer exec --nv --bind /cluster --pwd "$run_dir" "$NEXTSIMDG_GPU_SIF" \
        "$NEXTSIMDG_GPU_BUILD/nextsim" --config-file config.cfg
fi
ls -l "$run_dir"
