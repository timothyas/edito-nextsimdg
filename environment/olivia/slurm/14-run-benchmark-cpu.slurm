#!/bin/bash -l
#SBATCH --job-name=14-run-benchmark-cpu
#SBATCH --account=nn2993k
#SBATCH --partition=small
#SBATCH --qos=devel
#SBATCH --time=00:30:00
#SBATCH --nodes=1
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=16
#SBATCH --mem=32G
#SBATCH --export=NONE
#SBATCH --output=/cluster/projects/nn2993k/timith/edito-nextsimdg/environment/olivia/slurm/logs/%x-%j.out
#
# CPU step 14: the Mehlmann et al. (2021) benchmark with the serial + OpenMP build.
# The init file is generated in $NEXTSIMDG_DIR/run at configure time (step 12).
set -euo pipefail
module purge
module use /cluster/projects/nn2993k/timith/sw/modules
module load nextsimdg
# --export=NONE keeps the login shell out of the job, but Slurm then also hands srun
# steps an empty environment (no PATH, no NEXTSIMDG_*). Pass the job env on to srun.
export SLURM_EXPORT_ENV=ALL
RUNS=/cluster/work/projects/nn2993k/timith/nextsimdg-runs

RUN_DIR=$RUNS/benchmark-cpu-$SLURM_JOB_ID
mkdir -p "$RUN_DIR"
cp "$NEXTSIMDG_DIR/run/config_benchmark.cfg" "$NEXTSIMDG_DIR/run/init_benchmark_32x32.nc" "$RUN_DIR/"
cd "$RUN_DIR"
echo ">> serial+OpenMP benchmark in $RUN_DIR"
export OMP_NUM_THREADS=$SLURM_CPUS_PER_TASK
time srun "$NEXTSIMDG_CPU_BUILD/nextsim" --config-file config_benchmark.cfg
ls -l

