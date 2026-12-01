#!/bin/bash -l
#SBATCH --job-name=01-build-nextsimdg-gpu-env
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
# Verification step 1: build the nextsimdg-gpu image (%test runs at the end) and its modulefile.
set -euo pipefail
module purge
bash /cluster/projects/nn2993k/timith/edito-nextsimdg/environment/olivia/build-nextsimdg-gpu-env.sh
