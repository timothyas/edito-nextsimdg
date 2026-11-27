#!/usr/bin/env bash
#
# Compile neXtSIM-DG (serial + OpenMP) on a Zen5 CPU compute node with the NRIS 2025b
# toolchain loaded by `module load nextsimdg`, into $NEXTSIMDG_CPU_BUILD. The CMake
# configure step runs Python scripts (numpy + netCDF4), taken from the nextsimdg
# Tykky env. MPI builds (and domain_decomp partition files) are left out for now.
#
#   sbatch environment/olivia/slurm/12-build-nextsim-cpu.slurm [--clean]
#
# Extra cmake args: NEXTSIMDG_CMAKE_ARGS="-DDynamicsType=DG1" ...
# The clone must be at the commit pinned in nextsimdg-commit.sh.
#
set -euo pipefail

# shellcheck source=nextsimdg-commit.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/nextsimdg-commit.sh"

: "${NEXTSIMDG_ENV_PREFIX:?module load nextsimdg first}"
: "${NEXTSIMDG_DIR:?module load nextsimdg first}"
: "${NEXTSIMDG_CPU_BUILD:?module load nextsimdg first}"
[ -n "${EBROOTNETCDFMINCPLUSPLUS4:-}" ] || { echo "!! toolchain not loaded -- run on a compute node" >&2; exit 1; }
JOBS="${SLURM_CPUS_PER_TASK:-8}"
PYTHON="$NEXTSIMDG_ENV_PREFIX/bin/python"

if [ "${1:-}" = "--clean" ]; then
    echo ">> removing $NEXTSIMDG_CPU_BUILD"
    rm -rf "$NEXTSIMDG_CPU_BUILD"
fi

check_nextsimdg_commit
echo ">> build dir : $NEXTSIMDG_CPU_BUILD"
echo ">> python    : $PYTHON"
echo ">> jobs      : $JOBS"

# shellcheck disable=SC2086
cmake -S "$NEXTSIMDG_DIR" -B "$NEXTSIMDG_CPU_BUILD" \
    -DCMAKE_BUILD_TYPE=Release \
    -DWITH_THREADS=ON \
    -DPython_EXECUTABLE="$PYTHON" \
    ${NEXTSIMDG_CMAKE_ARGS:-}
cmake --build "$NEXTSIMDG_CPU_BUILD" -j "$JOBS"

ls -l "$NEXTSIMDG_CPU_BUILD/nextsim"
echo ">> built $NEXTSIMDG_CPU_BUILD/nextsim"
