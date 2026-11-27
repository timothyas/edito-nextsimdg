# Olivia environments for neXtSIM-DG

Agents must follow Sigma2's AI use policy
[here](https://www.sigma2.no/policy-agentic-ai-tools-hpc-systems).

Planned environments:

| env | purpose | status |
|---|---|---|
| `nese` (existing, `$WORK/nese/environment/olivia`) | pre/post-processing, plotting | in use; gaps listed below |
| `nextsimdg-cpu` | neXtSIM-DG on CPUs (MPI) | not started |
| `nextsimdg-gpu` | neXtSIM-DG on one GH200 GPU (Kokkos/CUDA) | this directory |

## GPU Environment: `nextsimdg-gpu`

```bash
module use /cluster/projects/nn2993k/timith/sw/modules
module load nextsimdg-gpu
apptainer exec --nv --bind /cluster "$NEXTSIMDG_GPU_SIF" \
    "$NEXTSIMDG_GPU_BUILD/nextsim" --config-file config_benchmark.cfg
```

Like `nese-anemoi`, the module is thin. It sets `NEXTSIMDG_GPU_SIF`,
`NEXTSIMDG_DIR` (the clone), `NEXTSIMDG_GPU_BUILD` (`$NEXTSIMDG_DIR/build-gpu`), and the
proxy, and it puts nothing on `PATH`. Olivia GPU nodes are GH200 (aarch64), so the image
only runs on `accel` nodes.

The image holds the **dependencies** only:
`nvcr.io/nvidia/cuda:12.9.1-devel-ubuntu24.04` (arm64), plus apt netcdf-c++4, Boost
(log, program_options), CMake, and python3 numpy + netCDF4. On top of that it installs
Eigen 3.4.1 in `/opt/eigen` and builds Kokkos 4.7.01 (CUDA + OpenMP + Serial,
`HOPPER90` / `ARMV9_GRACE`, PIC) in `/opt/kokkos`. The model is compiled from the bind-mounted clone by
`build-nextsim-gpu.sh`, so editing model code means re-running step 2 below, not
rebuilding the image.

**Pinned source:** `1c865e6c` on branch `fix/gpus-on-olivia` of the fork
<https://github.com/timothyas/nextsimdg> (remote `origin`; nextsimhub is `upstream`).
That's upstream develop `ce574983` (2026-11-26) plus two commits that fix Kokkos-only
breakage from upstream `a453e41ea`:
- `60910c32`: `ERA5Atmosphere.cpp` assigned a scalar to `getAutoRW()`, which is a
  `DeviceModelArray` under Kokkos and has no scalar `operator=`. It now uses
  `getHostRW()`, which is synced to the device on the next device access.
- `1c865e6c`: `testERA5Atm` aborted with `Kokkos::Cuda ... device not initialized`
  because it used doctest's own `main`. It now links `core/test/MainTest.cpp`, which
  calls `Kokkos::initialize`, as the other physics tests do.

No release tag has Kokkos. v0.3.1 (2024-07) and earlier are CPU-only, and Kokkos
entered the build in `0adc1f59` (2024-04-24).

`build-nextsim-gpu.sh` refuses to build if the clone's `HEAD` isn't the pinned commit.
To move the pin, update `NEXTSIMDG_COMMIT` in the script. For a one-off build of
whatever is checked out, set `NEXTSIMDG_COMMIT=""`.

Build options: `-DWITH_KOKKOS=ON -DKokkos_ENABLE_CUDA=ON -DWITH_THREADS=ON`
(default `DynamicsType=DG2`). Kokkos and MPI can't be combined in neXtSIM-DG yet, so
this is single GPU only. Extra cmake flags go in `NEXTSIMDG_CMAKE_ARGS`.

### Build and verification steps (`slurm/`)

Each step is a numbered Slurm script, and its log lands in `slurm/logs/<step>-<jobid>.out`.
Run them in order from the login node:

| step | script | what it checks |
|---|---|---|
| 1 | `sbatch slurm/01-build-nextsimdg-gpu-env.slurm` | image builds, `%test` passes, modulefile written |
| 2 | `sbatch slurm/02-build-nextsim-gpu.slurm [--clean]` | configure finds Kokkos 4.7.01, generates `run/*.nc`, `nextsim` links |
| 3 | `sbatch slurm/03-test-nextsim-gpu.slurm` | `nvidia-smi` in the image, `ctest` suite |
| 4 | `sbatch slurm/04-run-benchmark-gpu.slurm` | Mehlmann et al. (2021) benchmark runs on one GH200 |

Steps 1 and 2 use `accel` with `--gpus-per-node=0`, since compiling needs aarch64 but no GPU.
Step 4 runs in `/cluster/work/projects/nn2993k/timith/nextsimdg-runs/benchmark-gpu-<jobid>`.

To re-render only the modulefile: `bash build-nextsimdg-gpu-env.sh --modulefile-only`.

Defaults (override by exporting before running):

| var | default |
|---|---|
| `NEXTSIMDG_GPU_ENV_PREFIX` | `/cluster/projects/nn2993k/timith/sw/nextsimdg-gpu` |
| `NEXTSIMDG_GPU_SIF` | `$NEXTSIMDG_GPU_ENV_PREFIX/nextsimdg-gpu.sif` |
| `NEXTSIMDG_GPU_BASE_IMAGE` | `docker://nvcr.io/nvidia/cuda:12.9.1-devel-ubuntu24.04` |
| `NEXTSIMDG_KOKKOS_VERSION` / `_SHA256` | `4.7.01` / sha256 of the GitHub tag tarball |
| `NEXTSIMDG_EIGEN_VERSION` / `_SHA256` | `3.4.1` / sha256 of the GitLab tag tarball |
| `NEXTSIMDG_DIR` | `/cluster/projects/nn2993k/timith/nextsimdg` |
| `NEXTSIMDG_GPU_BUILD` | `$NEXTSIMDG_DIR/build-gpu` (gitignored by `/build*`) |
| `NEXTSIMDG_MODULES_ROOT` | `/cluster/projects/nn2993k/timith/sw/modules` |
| `NEXTSIMDG_HTTP_PROXY` | `http://10.63.2.48:3128/` |
| `NEXTSIMDG_APPTAINER_CACHEDIR` | `/cluster/projects/nn2993k/timith/sw/.apptainer-cache` (shared with nese) |

### Why not NRIS modules?

NRIS/GPU has CUDA 12.9.1, `Kokkos/4.7.01-GCC-14.3.0-CUDA-12.9.1`, Boost, Eigen, and netCDF-C,
but it's missing three things:

- **netCDF-C++4**: there is no module for it.
- **netCDF4-python**: the CMake configure step runs `run/make_init*.py` and
  `core/test/*.py` (numpy + netCDF4) to write restart/test files, and native pip
  installs aren't allowed on Olivia.
- **A PIC Kokkos**: NRIS Kokkos ships static `.a` files built without `-fPIC` (no GOT
  relocations, and it has `R_AARCH64_TLSLE_*` relocations). `nextsimlib` is a shared
  library, so it can't link them.

The image also doubles as a starting point for the EDITO container.

### Troubleshooting

- **`exec format error`** / the build script refuses to start: you're on an x86 login node.
  Use the Slurm scripts.
- **`%post` network failures**: check that the proxy reached the build
  (`APPTAINERENV_http_proxy`; the build script exports it).
- **`Eigen/src/Core/arch/GPU/PacketMath.h: error: expression must have integral or
  unscoped enum type`** (nvcc): this is Ubuntu's Eigen 3.4.0, which doesn't work with
  CUDA 12.9's half-precision headers. The image uses Eigen 3.4.1 (the version upstream
  CI uses) instead. We tested `core/src/ModelArray.cpp` with the real build flags:
  3.4.0 fails, 3.4.1 compiles, and 5.0.0 fails in `Half.h` / `ModelArraySlice.hpp`.
  After changing Eigen, rebuild with `--clean`, because the CMake cache keeps the old
  `Eigen3_DIR`.
- **apt `_apt` / sandbox permission errors under `--fakeroot`**: the def sets
  `APT::Sandbox::User "root"` for this.

## `nese` gaps for pre/post-processing (env 1)

`nese` already has numpy, scipy, netCDF4, xarray, dask, zarr, matplotlib, cartopy,
cmocean, pyproj, shapely, cfgrib/eccodes, and copernicusmarine. It's missing:

- `rasterio`, `scikit-image`: used by nextsimdg `run/gebco.py`, `ibcao.py`,
  `interpolators.py`, `projection.py` (bathymetry / land masks for init files)
- `cdsapi`: ERA5 forcing
- `ecmwf-opendata`: ECMWF IFS/ENS open data
- optional regridding: `xesmf`/`esmpy` or `pyresample`
- docs only: `sphinx_rtd_theme`, `breathe`, `exhale`
