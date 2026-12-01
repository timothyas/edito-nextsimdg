#!/bin/bash -l
#SBATCH --job-name=02-build-nextsim-gpu
#SBATCH --account=nn2993k
#SBATCH --partition=accel
#SBATCH --qos=devel
#SBATCH --time=01:00:00
#SBATCH --nodes=1
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=64
#SBATCH --mem=200G
#SBATCH --gpus-per-node=0
#SBATCH --export=NONE
#SBATCH --output=/cluster/projects/nn2993k/timith/edito-nextsimdg/environment/olivia/slurm/logs/%x-%j.out
#
# Verification step 2: compile neXtSIM-DG (Kokkos/CUDA) into $NEXTSIMDG_GPU_BUILD.
# Pass --clean to wipe the build dir first:  sbatch 02-build-nextsim-gpu.slurm --clean
set -euo pipefail
module purge
module use /cluster/projects/nn2993k/timith/sw/modules
module load nextsimdg-gpu
bash /cluster/projects/nn2993k/timith/edito-nextsimdg/environment/olivia/build-nextsim-gpu.sh "$@"
