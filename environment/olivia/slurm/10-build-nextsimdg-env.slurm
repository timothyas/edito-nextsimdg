#!/bin/bash -l
#SBATCH --job-name=10-build-nextsimdg-env
#SBATCH --account=nn2993k
#SBATCH --partition=small
#SBATCH --qos=devel
#SBATCH --time=01:00:00
#SBATCH --nodes=1
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=16
#SBATCH --mem=32G
#SBATCH --export=NONE
#SBATCH --output=/cluster/projects/nn2993k/timith/edito-nextsimdg/environment/olivia/slurm/logs/%x-%j.out
#
# CPU step 10: build the nextsimdg Tykky env from environment/environment.yaml and its
# modulefile. After editing environment.yaml:  sbatch 10-build-nextsimdg-env.slurm --rebuild
set -euo pipefail
module purge
bash /cluster/projects/nn2993k/timith/edito-nextsimdg/environment/olivia/build-nextsimdg-env.sh "$@"
