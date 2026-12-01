#!/bin/bash -l
#SBATCH --job-name=12-build-nextsim-cpu
#SBATCH --account=nn2993k
#SBATCH --partition=small
#SBATCH --qos=devel
#SBATCH --time=01:00:00
#SBATCH --nodes=1
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=64
#SBATCH --mem=64G
#SBATCH --export=NONE
#SBATCH --output=/cluster/projects/nn2993k/timith/edito-nextsimdg/environment/olivia/slurm/logs/%x-%j.out
#
# CPU step 12: build neXtSIM-DG (serial + OpenMP).
# Pass --clean to wipe the build dirs first:  sbatch 12-build-nextsim-cpu.slurm --clean
set -euo pipefail
module purge
module use /cluster/projects/nn2993k/timith/sw/modules
module load nextsimdg
# --export=NONE keeps the login shell out of the job, but Slurm then also hands srun
# steps an empty environment (no PATH, no NEXTSIMDG_*). Pass the job env on to srun.
export SLURM_EXPORT_ENV=ALL
bash /cluster/projects/nn2993k/timith/edito-nextsimdg/environment/olivia/build-nextsim-cpu.sh "$@"
