#!/bin/bash -l
#SBATCH --job-name=03-run-gpu
#SBATCH --account=nn2993k
#SBATCH --partition=accel
#SBATCH --qos=devel
#SBATCH --time=01:00:00
#SBATCH --nodes=1
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=16
#SBATCH --mem=64G
#SBATCH --export=NONE
#SBATCH --output=/cluster/projects/nn2993k/timith/edito-nextsimdg/era5-topaz4-25km/slurm/logs/%x-%j.out
#SBATCH --gpus-per-node=1
#
# Step 03: the same run on one GH200 with the Kokkos/CUDA build.
#   sbatch 03-run-gpu.slurm 2010-01-01 [days]
set -euo pipefail
module purge
module use /cluster/projects/nn2993k/timith/sw/modules
module load nextsimdg-gpu
# --export=NONE also empties the environment of srun steps; pass the job env on.
export SLURM_EXPORT_ENV=ALL
export OMP_NUM_THREADS=$SLURM_CPUS_PER_TASK
bash /cluster/projects/nn2993k/timith/edito-nextsimdg/era5-topaz4-25km/slurm/run-nextsim.sh gpu "${1:?usage: sbatch 03-run-gpu.slurm YYYY-MM-DD [days]}" "${2:-10}"
