#!/bin/bash -l
#SBATCH --job-name=02-run-cpu
#SBATCH --account=nn2993k
#SBATCH --partition=small
#SBATCH --time=24:00:00
#SBATCH --nodes=1
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=16
#SBATCH --mem=64G
#SBATCH --export=NONE
#SBATCH --output=/cluster/projects/nn2993k/timith/edito-nextsimdg/ifs-topaz5-10km/slurm/logs/%x-%j.out
#
# Step 2: run with the CPU (serial + OpenMP) build.
#   sbatch 02-run-cpu.slurm 2026-11-29 [days]
set -euo pipefail
module purge
module use /cluster/projects/nn2993k/timith/sw/modules
module load nextsimdg
# --export=NONE also empties the environment of srun steps; pass the job env on.
export SLURM_EXPORT_ENV=ALL
export OMP_NUM_THREADS=$SLURM_CPUS_PER_TASK
bash /cluster/projects/nn2993k/timith/edito-nextsimdg/ifs-topaz5-10km/slurm/run-nextsim.sh cpu "${1:?usage: sbatch 02-run-cpu.slurm YYYY-MM-DD [days]}" "${2:-10}"
echo ">> resource summary"
sacct -j "$SLURM_JOB_ID" --format=JobID,Elapsed,TotalCPU,MaxRSS,AllocCPUS,ReqMem
