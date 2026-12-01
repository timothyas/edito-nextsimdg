#!/bin/bash -l
#SBATCH --job-name=03-test-nextsim-gpu
#SBATCH --account=nn2993k
#SBATCH --partition=accel
#SBATCH --qos=devel
#SBATCH --time=00:30:00
#SBATCH --nodes=1
#SBATCH --ntasks=1
#SBATCH --cpus-per-task=16
#SBATCH --mem=64G
#SBATCH --gpus-per-node=1
#SBATCH --export=NONE
#SBATCH --output=/cluster/projects/nn2993k/timith/edito-nextsimdg/environment/olivia/slurm/logs/%x-%j.out
#
# Verification step 3: GPU visible in the image, then the nextsimdg ctest suite.
set -euo pipefail
module purge
module use /cluster/projects/nn2993k/timith/sw/modules
module load nextsimdg-gpu
export OMP_NUM_THREADS=$SLURM_CPUS_PER_TASK
# --export=NONE keeps the login shell out of the job, but Slurm then also hands srun
# steps an empty environment (no PATH, no NEXTSIMDG_*). Pass the job env on to srun.
export SLURM_EXPORT_ENV=ALL

srun apptainer exec --nv --bind /cluster "$NEXTSIMDG_GPU_SIF" nvidia-smi
srun apptainer exec --nv --bind /cluster "$NEXTSIMDG_GPU_SIF" \
    ctest --test-dir "$NEXTSIMDG_GPU_BUILD" --output-on-failure
