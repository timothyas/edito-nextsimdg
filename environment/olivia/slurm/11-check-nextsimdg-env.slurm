#!/bin/bash -l
#SBATCH --job-name=11-check-nextsimdg-env
#SBATCH --account=nn2993k
#SBATCH --partition=small
#SBATCH --qos=devel
#SBATCH --time=00:20:00
#SBATCH --nodes=1
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=4
#SBATCH --mem=16G
#SBATCH --export=NONE
#SBATCH --output=/cluster/projects/nn2993k/timith/edito-nextsimdg/environment/olivia/slurm/logs/%x-%j.out
#
# CPU step 11: imports, xESMF + pyresample regridding, and a nextsimdg init script.
set -euo pipefail
module purge
module use /cluster/projects/nn2993k/timith/sw/modules
module load nextsimdg
# --export=NONE keeps the login shell out of the job, but Slurm then also hands srun
# steps an empty environment (no PATH, no NEXTSIMDG_*). Pass the job env on to srun.
export SLURM_EXPORT_ENV=ALL
python /cluster/projects/nn2993k/timith/edito-nextsimdg/environment/olivia/check-nextsimdg-env.py
