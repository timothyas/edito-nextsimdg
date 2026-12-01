# Sourced by build-nextsim-gpu.sh and build-nextsim-cpu.sh: the one nextsimdg pin.
#
# No release tag has Kokkos support, so we pin a commit of upstream develop
# (github.com/nextsimhub/nextsimdg), which includes the Kokkos fixes for ERA5Atmosphere
# and testERA5Atm. Set NEXTSIMDG_COMMIT="" to build whatever is
# checked out.

NEXTSIMDG_COMMIT="${NEXTSIMDG_COMMIT-35c658b6}"

check_nextsimdg_commit() {
    local head pinned
    head="$(git -C "$NEXTSIMDG_DIR" rev-parse HEAD)"
    if [ -n "$NEXTSIMDG_COMMIT" ]; then
        pinned="$(git -C "$NEXTSIMDG_DIR" rev-parse "$NEXTSIMDG_COMMIT^{commit}")"
        if [ "$head" != "$pinned" ]; then
            echo "!! $NEXTSIMDG_DIR is at ${head:0:9}, expected pinned $NEXTSIMDG_COMMIT" >&2
            echo "!!   git -C $NEXTSIMDG_DIR checkout $NEXTSIMDG_COMMIT   (or NEXTSIMDG_COMMIT=\"\" to skip)" >&2
            return 1
        fi
    fi
    echo ">> nextsimdg : $NEXTSIMDG_DIR (${head:0:9}${NEXTSIMDG_COMMIT:+, pinned})"
    git -C "$NEXTSIMDG_DIR" status --short
}
