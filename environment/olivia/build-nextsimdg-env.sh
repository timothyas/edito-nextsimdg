#!/usr/bin/env bash
#
# Build (or update) the containerised `nextsimdg` Python environment on Olivia with
# hpc-container-wrapper (Tykky), and install its Lmod modulefile. Repeatable.
#
#   sbatch environment/olivia/slurm/10-build-nextsimdg-env.slurm
#   bash environment/olivia/build-nextsimdg-env.sh --modulefile-only
#
set -euo pipefail

# --- config (override via environment) ---------------------------------------
PREFIX="${NEXTSIMDG_ENV_PREFIX:-/cluster/projects/nn2993k/timith/sw/nextsimdg}"
NEXTSIMDG_DIR="${NEXTSIMDG_DIR:-/cluster/projects/nn2993k/timith/nextsimdg}"
MODULES_ROOT="${NEXTSIMDG_MODULES_ROOT:-/cluster/projects/nn2993k/timith/sw/modules}"
HCW_MOD="${NEXTSIMDG_HCW_MOD:-hpc-container-wrapper/0.5.1-CPU}"
HTTP_PROXY_URL="${NEXTSIMDG_HTTP_PROXY:-http://10.63.2.48:3128/}"
APPTAINER_CACHEDIR="${NEXTSIMDG_APPTAINER_CACHEDIR:-/cluster/projects/nn2993k/timith/sw/.apptainer-cache}"
export APPTAINER_CACHEDIR

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ENV_YAML="$(cd "$SCRIPT_DIR/.." && pwd)/environment.yaml"

echo ">> prefix       : $PREFIX"
echo ">> env yaml     : $ENV_YAML"
echo ">> nextsimdg    : $NEXTSIMDG_DIR"
echo ">> modules root : $MODULES_ROOT"

write_modulefile() {
    mkdir -p "$MODULES_ROOT/nextsimdg"
    local modfile="$MODULES_ROOT/nextsimdg/olivia.lua"
    sed -e "s#@PREFIX@#${PREFIX}#g" \
        -e "s#@NEXTSIMDG_DIR@#${NEXTSIMDG_DIR}#g" \
        -e "s#@HTTP_PROXY@#${HTTP_PROXY_URL}#g" \
        -e "s#@ENV_YAML@#${ENV_YAML}#g" \
        -e "s#@VERSION@#$(date +%Y%m%d)#g" \
        "$SCRIPT_DIR/modulefile-nextsimdg.lua.in" > "$modfile"
    echo ">> wrote modulefile $modfile"
}

if [ "${1:-}" = "--modulefile-only" ]; then
    write_modulefile
    exit 0
fi

[ -f "$ENV_YAML" ] || { echo "!! missing $ENV_YAML" >&2; exit 1; }

export http_proxy="$HTTP_PROXY_URL" https_proxy="$HTTP_PROXY_URL"
mkdir -p "$APPTAINER_CACHEDIR"

# Tykky builds under /tmp/$USER/cw-* and sometimes leaves write-protected dirs behind.
if compgen -G "/tmp/${USER}/cw-*" > /dev/null 2>&1; then
    echo ">> clearing stale /tmp/${USER}/cw-* build dirs"
    chmod -R u+w /tmp/"${USER}"/cw-* 2>/dev/null || true
    rm -rf /tmp/"${USER}"/cw-* || true
fi

module load NRIS/CPU
module load "$HCW_MOD"

# Tykky cannot re-solve an existing install from a yaml, and its bin/ wrappers hardcode
# the install path (so no build-elsewhere-and-move). After editing environment.yaml,
# pass --rebuild, which removes $PREFIX and builds it again in place.
# A valid install has share/conf.yaml; a bare dir is a failed/partial build.
if [ -f "$PREFIX/share/conf.yaml" ] && [ "${1:-}" != "--rebuild" ]; then
    echo ">> $PREFIX is a valid install -- pass --rebuild after editing environment.yaml"
else
    rm -rf "$PREFIX"
    mkdir -p "$(dirname "$PREFIX")"
    conda-containerize new --mamba --prefix "$PREFIX" "$ENV_YAML"
fi

write_modulefile

cat <<EOF

Done. Next:

    module load nextsimdg
    sbatch $SCRIPT_DIR/slurm/11-check-nextsimdg-env.slurm
EOF
