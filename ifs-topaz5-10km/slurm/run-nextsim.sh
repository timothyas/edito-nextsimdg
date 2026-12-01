#!/usr/bin/env bash
#
# Render config_ifs_topaz5.cfg.in for one start date and run neXtSIM-DG in a fresh run
# directory. Called by 02-run-cpu.slurm and 03-run-gpu.slurm.
#
#   run-nextsim.sh <cpu|gpu> <start YYYY-MM-DD> [days]
#
set -euo pipefail
target=$1 start=$2 days=${3:-10}
here="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
data="${IFS_TOPAZ5_DATA:-/cluster/work/projects/nn2993k/timith/edito-nextsim/ifs-topaz5-10km}/$start"
stop=$(date -u -d "$start + $days days" +%F)
ifs_file=$(ls "$data"/IFS_"$start"_*.nc | tail -1)
topaz5_file=$(ls "$data"/TOPAZ5_*.nc | tail -1)

run_dir="$data/run-$target-${SLURM_JOB_ID:-$$}"
mkdir -p "$run_dir"
sed -e "s#@INIT_FILE@#$data/init_10km_NH_border_$start.nc#" \
    -e "s#@START@#$start#g" -e "s#@STOP@#$stop#" \
    -e "s#@IFS_FILE@#$ifs_file#" \
    -e "s#@TOPAZ5_FILE@#$topaz5_file#" \
    "$here/config_ifs_topaz5.cfg.in" > "$run_dir/config.cfg"
cd "$run_dir"
echo ">> $target run $start + $days days in $run_dir"

if [ "$target" = cpu ]; then
    time srun "$NEXTSIMDG_CPU_BUILD/nextsim" --config-file config.cfg
else
    nvidia-smi --query-gpu=timestamp,memory.used,memory.total,utilization.gpu --format=csv -l 30 > gpu-usage.csv &
    gpu_monitor=$!
    time srun apptainer exec --nv --bind /cluster --pwd "$run_dir" "$NEXTSIMDG_GPU_SIF" \
        "$NEXTSIMDG_GPU_BUILD/nextsim" --config-file config.cfg
    kill "$gpu_monitor"
    echo ">> peak GPU memory: $(tail -n +2 gpu-usage.csv | cut -d, -f2 | sort -n | tail -1)"
fi
ls -l "$run_dir"
du -sh "$run_dir"
