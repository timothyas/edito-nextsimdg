#!/bin/bash -l
#SBATCH --job-name=13-test-nextsim-cpu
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
# CPU step 13: ctest on the serial + OpenMP build.
set -euo pipefail
module purge
module use /cluster/projects/nn2993k/timith/sw/modules
module load nextsimdg
export OMP_NUM_THREADS=$SLURM_CPUS_PER_TASK
ctest --test-dir "$NEXTSIMDG_CPU_BUILD" --output-on-failure
