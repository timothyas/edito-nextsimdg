#!/bin/bash -l
#SBATCH --job-name=01-prep
#SBATCH --account=nn2993k
#SBATCH --partition=small
#SBATCH --time=06:00:00
#SBATCH --nodes=1
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=8
#SBATCH --mem=32G
#SBATCH --export=NONE
#SBATCH --output=/cluster/projects/nn2993k/timith/edito-nextsimdg/era5-topaz4-25km/slurm/logs/%x-%j.out
#
# Step 01: download ERA5 + TOPAZ4 and write forcing + initial state for one start date.
#   sbatch 01-prep.slurm 2010-01-01 [days]
set -euo pipefail
module purge
module use /cluster/projects/nn2993k/timith/sw/modules
module load nextsimdg
cd /cluster/projects/nn2993k/timith/edito-nextsimdg/era5-topaz4-25km
start=${1:?usage: sbatch 01-prep.slurm YYYY-MM-DD [days]} days=${2:-10}
python prep_topaz4.py --start "$start" --days "$days"
python prep_era5.py --start "$start" --days "$days"
python compare.py --start "$start" ic
