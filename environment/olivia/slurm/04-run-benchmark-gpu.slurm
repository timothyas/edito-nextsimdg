#!/bin/bash -l
#SBATCH --job-name=04-run-benchmark-gpu
#SBATCH --account=nn2993k
#SBATCH --partition=accel
#SBATCH --qos=devel
#SBATCH --time=00:30:00
#SBATCH --nodes=1
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=16
#SBATCH --mem=64G
#SBATCH --gpus-per-node=1
#SBATCH --export=NONE
#SBATCH --output=/cluster/projects/nn2993k/timith/edito-nextsimdg/environment/olivia/slurm/logs/%x-%j.out
#
# Verification step 4: run the Mehlmann et al. (2021) benchmark (run/config_benchmark.cfg)
# on one GH200. The init file is generated in $NEXTSIMDG_DIR/run at configure time (step 2).
set -euo pipefail
module purge
module use /cluster/projects/nn2993k/timith/sw/modules
module load nextsimdg-gpu
export OMP_NUM_THREADS=$SLURM_CPUS_PER_TASK
# --export=NONE keeps the login shell out of the job, but Slurm then also hands srun
# steps an empty environment (no PATH, no NEXTSIMDG_*). Pass the job env on to srun.
export SLURM_EXPORT_ENV=ALL

RUN_DIR=/cluster/work/projects/nn2993k/timith/nextsimdg-runs/benchmark-gpu-$SLURM_JOB_ID
mkdir -p "$RUN_DIR"
cp "$NEXTSIMDG_DIR/run/config_benchmark.cfg" "$NEXTSIMDG_DIR/run/init_benchmark_32x32.nc" "$RUN_DIR/"
cd "$RUN_DIR"
echo ">> run dir: $RUN_DIR"

time srun apptainer exec --nv --bind /cluster --pwd "$RUN_DIR" "$NEXTSIMDG_GPU_SIF" \
    "$NEXTSIMDG_GPU_BUILD/nextsim" --config-file config_benchmark.cfg
ls -l "$RUN_DIR"
