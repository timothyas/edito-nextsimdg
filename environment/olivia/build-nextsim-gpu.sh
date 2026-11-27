#!/usr/bin/env bash
#
# Compile neXtSIM-DG (Kokkos/CUDA) from the clone at $NEXTSIMDG_DIR inside the
# nextsimdg-gpu image, into $NEXTSIMDG_GPU_BUILD. Needs an aarch64 `accel` node;
# no GPU is required to compile.
#
#   module load nextsimdg-gpu
#   bash environment/olivia/build-nextsim-gpu.sh            # configure + build
#   bash environment/olivia/build-nextsim-gpu.sh --clean    # wipe the build dir first
#
# Extra cmake args can be passed via NEXTSIMDG_CMAKE_ARGS, e.g.
#   NEXTSIMDG_CMAKE_ARGS="-DDynamicsType=DG1" bash .../build-nextsim-gpu.sh
#
# Reproducibility: the clone must be at NEXTSIMDG_COMMIT (no release tag has Kokkos
# support): branch fix/gpus-on-olivia of github.com/timothyas/nextsimdg, which is
# upstream develop ce574983 plus the Kokkos fixes for ERA5Atmosphere and testERA5Atm.
# Set NEXTSIMDG_COMMIT="" to build whatever is checked out.
#
set -euo pipefail

NEXTSIMDG_COMMIT="${NEXTSIMDG_COMMIT-1c865e6c}"

: "${NEXTSIMDG_GPU_SIF:?module load nextsimdg-gpu first}"
: "${NEXTSIMDG_DIR:?module load nextsimdg-gpu first}"
: "${NEXTSIMDG_GPU_BUILD:?module load nextsimdg-gpu first}"
JOBS="${SLURM_CPUS_PER_TASK:-8}"

[ "$(uname -m)" = "aarch64" ] || { echo "!! run on an aarch64 'accel' node" >&2; exit 1; }

if [ "${1:-}" = "--clean" ]; then
    echo ">> removing $NEXTSIMDG_GPU_BUILD"
    rm -rf "$NEXTSIMDG_GPU_BUILD"
fi

head="$(git -C "$NEXTSIMDG_DIR" rev-parse HEAD)"
if [ -n "$NEXTSIMDG_COMMIT" ]; then
    pinned="$(git -C "$NEXTSIMDG_DIR" rev-parse "$NEXTSIMDG_COMMIT^{commit}")"
    if [ "$head" != "$pinned" ]; then
        echo "!! $NEXTSIMDG_DIR is at ${head:0:9}, expected pinned $NEXTSIMDG_COMMIT" >&2
        echo "!!   git -C $NEXTSIMDG_DIR checkout $NEXTSIMDG_COMMIT   (or NEXTSIMDG_COMMIT=\"\" to skip)" >&2
        exit 1
    fi
fi
echo ">> nextsimdg : $NEXTSIMDG_DIR (${head:0:9}${NEXTSIMDG_COMMIT:+, pinned})"
git -C "$NEXTSIMDG_DIR" status --short
echo ">> build dir : $NEXTSIMDG_GPU_BUILD"
echo ">> image     : $NEXTSIMDG_GPU_SIF"
echo ">> jobs      : $JOBS"

run() { apptainer exec --bind /cluster "$NEXTSIMDG_GPU_SIF" "$@"; }

# shellcheck disable=SC2086
run cmake -S "$NEXTSIMDG_DIR" -B "$NEXTSIMDG_GPU_BUILD" \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_CXX_COMPILER=/opt/kokkos/bin/nvcc_wrapper \
    -DWITH_KOKKOS=ON \
    -DKokkos_ENABLE_CUDA=ON \
    -DWITH_THREADS=ON \
    ${NEXTSIMDG_CMAKE_ARGS:-}
run cmake --build "$NEXTSIMDG_GPU_BUILD" -j "$JOBS"

ls -l "$NEXTSIMDG_GPU_BUILD/nextsim"
echo ">> built $NEXTSIMDG_GPU_BUILD/nextsim"
