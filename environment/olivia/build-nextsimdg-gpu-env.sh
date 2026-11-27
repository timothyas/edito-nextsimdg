#!/usr/bin/env bash
#
# Build (or rebuild) the `nextsimdg-gpu` Apptainer image on Olivia and install a
# Lmod modulefile for it. Repeatable: safe to re-run.
#
#   sbatch environment/olivia/slurm/01-build-nextsimdg-gpu-env.slurm
#   # or, inside an aarch64 `accel` allocation (no GPU needed):
#   bash environment/olivia/build-nextsimdg-gpu-env.sh
#   bash environment/olivia/build-nextsimdg-gpu-env.sh --modulefile-only
#
set -euo pipefail

# --- config (override via environment) --------------------------------------
PREFIX="${NEXTSIMDG_GPU_ENV_PREFIX:-/cluster/projects/nn2993k/timith/sw/nextsimdg-gpu}"
SIF="${NEXTSIMDG_GPU_SIF:-$PREFIX/nextsimdg-gpu.sif}"
BASE_IMAGE="${NEXTSIMDG_GPU_BASE_IMAGE:-docker://nvcr.io/nvidia/cuda:12.9.1-devel-ubuntu24.04}"
KOKKOS_VERSION="${NEXTSIMDG_KOKKOS_VERSION:-4.7.01}"
# sha256 of github.com/kokkos/kokkos/archive/refs/tags/4.7.01.tar.gz (matches NRIS's easyconfig)
KOKKOS_SHA256="${NEXTSIMDG_KOKKOS_SHA256:-cebf6daeb99c95e3d4116ea0d97c94b6a521c0cff1f5e613f127f6beea960ac7}"
EIGEN_VERSION="${NEXTSIMDG_EIGEN_VERSION:-3.4.1}"
# sha256 of gitlab.com/libeigen/eigen/-/archive/3.4.1/eigen-3.4.1.tar.gz
EIGEN_SHA256="${NEXTSIMDG_EIGEN_SHA256:-b93c667d1b69265cdb4d9f30ec21f8facbbe8b307cf34c0b9942834c6d4fdbe2}"
NEXTSIMDG_DIR="${NEXTSIMDG_DIR:-/cluster/projects/nn2993k/timith/nextsimdg}"
NEXTSIMDG_GPU_BUILD="${NEXTSIMDG_GPU_BUILD:-$NEXTSIMDG_DIR/build-gpu}"
MODULES_ROOT="${NEXTSIMDG_MODULES_ROOT:-/cluster/projects/nn2993k/timith/sw/modules}"
HTTP_PROXY_URL="${NEXTSIMDG_HTTP_PROXY:-http://10.63.2.48:3128/}"
APPTAINER_CACHEDIR="${NEXTSIMDG_APPTAINER_CACHEDIR:-/cluster/projects/nn2993k/timith/sw/.apptainer-cache}"
export APPTAINER_CACHEDIR

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEF_IN="$SCRIPT_DIR/nextsimdg-gpu.def.in"
MODFILE_IN="$SCRIPT_DIR/modulefile-nextsimdg-gpu.lua.in"
VERSION="$(date +%Y%m%d)"

echo ">> prefix       : $PREFIX"
echo ">> image        : $SIF"
echo ">> base image   : $BASE_IMAGE"
echo ">> kokkos       : $KOKKOS_VERSION"
echo ">> eigen        : $EIGEN_VERSION"
echo ">> nextsimdg    : $NEXTSIMDG_DIR"
echo ">> build dir    : $NEXTSIMDG_GPU_BUILD"
echo ">> modules root : $MODULES_ROOT"

write_modulefile() {
    mkdir -p "$MODULES_ROOT/nextsimdg-gpu"
    local modfile="$MODULES_ROOT/nextsimdg-gpu/olivia.lua"
    sed -e "s#@PREFIX@#${PREFIX}#g" \
        -e "s#@SIF@#${SIF}#g" \
        -e "s#@BASE_IMAGE@#${BASE_IMAGE}#g" \
        -e "s#@NEXTSIMDG_DIR@#${NEXTSIMDG_DIR}#g" \
        -e "s#@NEXTSIMDG_GPU_BUILD@#${NEXTSIMDG_GPU_BUILD}#g" \
        -e "s#@HTTP_PROXY@#${HTTP_PROXY_URL}#g" \
        -e "s#@VERSION@#${VERSION}#g" \
        "$MODFILE_IN" > "$modfile"
    echo ">> wrote modulefile $modfile"
}

if [ "${1:-}" = "--modulefile-only" ]; then
    write_modulefile
    exit 0
fi

# --- 1. guards -------------------------------------------------------------
if [ "$(uname -m)" != "aarch64" ]; then
    echo "!! $(uname -m) host -- the image is aarch64; run on an Olivia 'accel' node" >&2
    echo "!!   sbatch $SCRIPT_DIR/slurm/01-build-nextsimdg-gpu-env.slurm" >&2
    exit 1
fi
[ -n "${SLURM_JOB_ID:-}" ] || echo "!! warning: no SLURM allocation -- the build is heavy" >&2
[ -f "$DEF_IN" ] || { echo "!! missing $DEF_IN" >&2; exit 1; }
[ -f "$MODFILE_IN" ] || { echo "!! missing $MODFILE_IN" >&2; exit 1; }

# --- 2. proxy (%post does NOT inherit the caller's env) ---------------------
export http_proxy="$HTTP_PROXY_URL" https_proxy="$HTTP_PROXY_URL"
export APPTAINERENV_http_proxy="$HTTP_PROXY_URL" APPTAINERENV_https_proxy="$HTTP_PROXY_URL"
mkdir -p "$APPTAINER_CACHEDIR" "$PREFIX"

# --- 3. render the def (build dir off /cluster) -----------------------------
GEN_DIR="$(mktemp -d "${TMPDIR:-/tmp}/nextsimdg-gpu-build.XXXXXX")"
case "$GEN_DIR" in /cluster/*) GEN_DIR="$(mktemp -d /tmp/nextsimdg-gpu-build.XXXXXX)" ;; esac
trap 'rm -rf "$GEN_DIR"' EXIT
sed -e "s#@BASE_IMAGE@#${BASE_IMAGE#docker://}#g" \
    -e "s#@HTTP_PROXY@#${HTTP_PROXY_URL}#g" \
    -e "s#@KOKKOS_VERSION@#${KOKKOS_VERSION}#g" \
    -e "s#@KOKKOS_SHA256@#${KOKKOS_SHA256}#g" \
    -e "s#@EIGEN_VERSION@#${EIGEN_VERSION}#g" \
    -e "s#@EIGEN_SHA256@#${EIGEN_SHA256}#g" \
    -e "s#@VERSION@#${VERSION}#g" \
    "$DEF_IN" > "$GEN_DIR/nextsimdg-gpu.def"

# --- 4. build (.tmp + mv: an interrupted build leaves no half-written .sif) ---
TMP_SIF="$SIF.tmp.$$"
echo ">> building $SIF"
( cd "$GEN_DIR" && apptainer build --fakeroot "$TMP_SIF" "$GEN_DIR/nextsimdg-gpu.def" )
mv -f "$TMP_SIF" "$SIF"
echo ">> wrote $SIF"

write_modulefile

cat <<EOF

Done. Next:

    module load nextsimdg-gpu
    sbatch $SCRIPT_DIR/slurm/02-build-nextsim-gpu.slurm
EOF
