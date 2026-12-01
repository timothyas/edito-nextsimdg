#!/bin/bash -l
#SBATCH --job-name=02-run-cpu
#SBATCH --account=nn2993k
#SBATCH --partition=small
#SBATCH --qos=devel
#SBATCH --time=01:00:00
#SBATCH --nodes=1
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=16
#SBATCH --mem=32G
#SBATCH --export=NONE
#SBATCH --output=/cluster/projects/nn2993k/timith/edito-nextsimdg/era5-topaz4-25km/slurm/logs/%x-%j.out
#
# Step 02: 10-day run with the CPU (serial + OpenMP) build.
#   sbatch 02-run-cpu.slurm 2010-01-01 [days]
set -euo pipefail
module purge
module use /cluster/projects/nn2993k/timith/sw/modules
module load nextsimdg
# --export=NONE also empties the environment of srun steps; pass the job env on.
export SLURM_EXPORT_ENV=ALL
export OMP_NUM_THREADS=$SLURM_CPUS_PER_TASK
bash /cluster/projects/nn2993k/timith/edito-nextsimdg/era5-topaz4-25km/slurm/run-nextsim.sh cpu "${1:?usage: sbatch 02-run-cpu.slurm YYYY-MM-DD [days]}" "${2:-10}"
