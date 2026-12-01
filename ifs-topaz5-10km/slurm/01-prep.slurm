#!/bin/bash -l
#SBATCH --job-name=01-prep
#SBATCH --account=nn2993k
#SBATCH --partition=small
#SBATCH --time=03:00:00
#SBATCH --nodes=1
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=8
#SBATCH --mem=64G
#SBATCH --export=NONE
#SBATCH --output=/cluster/projects/nn2993k/timith/edito-nextsimdg/ifs-topaz5-10km/slurm/logs/%x-%j.out
#
# Step 01: download TOPAZ5 + IFS ENS and write forcing + initial state for one start date.
# Each step runs under /usr/bin/time -v (peak memory, CPU use); disk use is listed at the end.
#   sbatch 01-prep.slurm 2026-11-29 [days]
set -euo pipefail
module purge
module use /cluster/projects/nn2993k/timith/sw/modules
module load nextsimdg
cd /cluster/projects/nn2993k/timith/edito-nextsimdg/ifs-topaz5-10km
start=${1:?usage: sbatch 01-prep.slurm YYYY-MM-DD [days]} days=${2:-10}
data=${IFS_TOPAZ5_DATA:-/cluster/work/projects/nn2993k/timith/edito-nextsim/ifs-topaz5-10km}/$start
/usr/bin/time -v python prep_topaz5.py --start "$start" --days "$days"
/usr/bin/time -v python prep_ifs.py --start "$start" --days "$days"
/usr/bin/time -v python compare.py --start "$start" ic
du -sh "$data"/raw/* "$data"/*.nc "$data"
