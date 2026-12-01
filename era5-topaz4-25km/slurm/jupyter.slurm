#!/bin/bash -l
#SBATCH --job-name=jupyter
#SBATCH --account=nn2993k
#SBATCH --partition=small
#SBATCH --time=04:00:00
#SBATCH --nodes=1
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=4
#SBATCH --mem=16G
#SBATCH --export=NONE
#SBATCH --output=/cluster/projects/nn2993k/timith/edito-nextsimdg/era5-topaz4-25km/slurm/logs/%x-%j.out
#
# JupyterLab on a compute node with the nextsimdg env. The log prints the SSH tunnel and
# the URL (with token) to open locally.
#   sbatch slurm/jupyter.slurm
set -euo pipefail
module purge
module use /cluster/projects/nn2993k/timith/sw/modules
module load nextsimdg
node=$(hostname -s)
port=$(shuf -i 20000-40000 -n 1)
cat <<MSG
>> JupyterLab on $node:$port. From your laptop:
     ssh -N -L $port:$node:$port $USER@olivia.sigma2.no
   then open http://127.0.0.1:$port/lab (your Jupyter password, or the ?token= URL printed below).
MSG
cd /cluster/projects/nn2993k/timith/edito-nextsimdg/era5-topaz4-25km
jupyter lab --no-browser --ip="$node" --port="$port"
