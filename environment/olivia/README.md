# Olivia environments for neXtSIM-DG

Agents must follow Sigma2's AI use policy
[here](https://www.sigma2.no/policy-agentic-ai-tools-hpc-systems).

Environments (`module use /cluster/projects/nn2993k/timith/sw/modules` first):

| module | purpose | how |
|---|---|---|
| `nextsimdg` | pre/post-processing, plotting; build/run neXtSIM-DG on CPUs (serial + OpenMP) | Tykky Python env + NRIS Zen5 modules |
| `nextsimdg-gpu` | neXtSIM-DG on one GH200 GPU (Kokkos/CUDA) | Apptainer image |

The two modules conflict, so load one at a time. Both compile the same clone,
`$NEXTSIMDG_DIR`, at the commit pinned in `nextsimdg-commit.sh` (see "Pinned source"
below), into separate build dirs.

## Olivia specifics

- **Partitions:** `small` for CPU jobs (x86_64) and `accel` for GPU jobs (aarch64 GH200).
  There is no `normal` partition.
- **Short jobs:** `--qos=devel` allows up to 2 h and at most 2 jobs per user, and usually
  starts much sooner. A pending job can be moved with `scontrol update jobid=<id> qos=devel`.
- **Architectures:** login and `small` nodes are x86_64, and `accel` nodes are aarch64. The
  Tykky Python env (`nextsimdg`) is x86_64 only, so it can't run inside a job on an `accel`
  node. Run Python pre/post-processing as a separate CPU job, chained with
  `--dependency=afterok:<id>` if needed. The GPU image is the reverse: it only runs on
  `accel`.
- **Python on login nodes:** if `python` isn't found after `module load nextsimdg`, call
  `/cluster/projects/nn2993k/timith/sw/nextsimdg/bin/python` directly. Keep login-node work
  light.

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

**Pinned source:** upstream `develop` at `35c658b6` (2026-11-30,
<https://github.com/nextsimhub/nextsimdg>; remote `upstream`, the fork
<https://github.com/timothyas/nextsimdg> is `origin`). Upstream `afd502cd` and `eacae606`
carry the Kokkos fixes we used to keep on the fork's `fix/gpus-on-olivia` branch
(`getHostRW()` instead of `getAutoRW()` in `ERA5Atmosphere.cpp`, and `testERA5Atm`
linking `core/test/MainTest.cpp`), so that branch is no longer needed. On 2026-12-01 the
GPU build passed all 40 tests, and the 10 km forecast matched the old pin within GPU
run-to-run noise.

No release tag has Kokkos. v0.3.1 (2024-07) and earlier are CPU-only, and Kokkos
entered the build in `0adc1f59` (2024-04-24).

`build-nextsim-gpu.sh` and `build-nextsim-cpu.sh` both source `nextsimdg-commit.sh`, and
refuse to build if the clone's `HEAD` isn't the pinned commit. To move the pin, update
`NEXTSIMDG_COMMIT` there. For a one-off build of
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

## CPU Environment: `nextsimdg`

```bash
module load nextsimdg
python ...                      # anywhere, including login nodes, after loading module
OMP_NUM_THREADS=16 srun "$NEXTSIMDG_CPU_BUILD/nextsim" --config-file config.cfg   # compute node
```

There are two parts:

- **Python env (everywhere).** A Tykky container built from the portable
  `environment/environment.yaml` (conda-forge, Python 3.13, no MPI). It has the
  xarray/dask stack, netCDF4/h5netcdf/zarr, pyproj, shapely, rasterio, scikit-image,
  cartopy, cmocean, jupyter, regridding (`xesmf` + `esmpy` with the `nompi` ESMF build,
  and `pyresample`), and data access (`copernicusmarine`, `cdsapi`, `ecmwf-opendata`,
  `cfgrib`/eccodes). Its `bin/` is prepended last, so its `python` wins.
- **Model toolchain (compute nodes only).** NRIS Zen5 modules from the 2025b toolchain
  (the same GCC 14.3.0 / OpenMPI 5.0.8 stack as `nese`): `netCDF-C++4/4.3.1-gompi-2025b`
  (netCDF 4.9.3), `Boost/1.88.0-GCC-14.3.0`, `Eigen/3.4.0-GCCcore-14.3.0` and
  `CMake/3.31.8-GCCcore-14.3.0`. None of these exist in the Zen4 login tree, so on a login
  node the module is Python-only and says so.

The model is built natively, not in a container, as a single **serial + OpenMP** build
(`-DWITH_THREADS=ON`) in `$NEXTSIMDG_CPU_BUILD` (`build-cpu`). The configure step's Python
scripts use the Tykky env (`-DPython_EXECUTABLE=$NEXTSIMDG_ENV_PREFIX/bin/python`).

**No MPI build for now.** MPI runs need partition files from `domain_decomp`, which needs
Zoltan. NRIS's `Zoltan/3.901-foss-2025a` links ParMETIS, whose install is restricted to
the `dgi` group (licence). `decomp` itself only uses Zoltan's geometric RCB method, so a
plain Zoltan 3.901 (`--with-parmetis`/`--with-scotch` off, their defaults) would be enough
if we add MPI later. The model itself doesn't use Zoltan or ParMETIS.

### Build and verification steps (`slurm/`)

| step | script | what it checks |
|---|---|---|
| 10 | `sbatch slurm/10-build-nextsimdg-env.slurm [--rebuild]` | Tykky env built, modulefile written |
| 11 | `sbatch slurm/11-check-nextsimdg-env.slurm` | imports; xESMF and pyresample regrid a lat-lon field to EPSG:3413; `make_init_benchmark.py` runs |
| 12 | `sbatch slurm/12-build-nextsim-cpu.slurm [--clean]` | serial + OpenMP `nextsim` links |
| 13 | `sbatch slurm/13-test-nextsim-cpu.slurm` | ctest |
| 14 | `sbatch slurm/14-run-benchmark-cpu.slurm` | Mehlmann et al. (2021) benchmark with 16 OpenMP threads |

Tykky can't re-solve an existing install, and its wrappers hardcode the install path.
So after editing `environment.yaml`, step 10 needs `--rebuild`, which deletes the env and
builds it again in place. To re-render only the modulefile:
`bash build-nextsimdg-env.sh --modulefile-only`.

Defaults (override by exporting before running):

| var | default |
|---|---|
| `NEXTSIMDG_ENV_PREFIX` | `/cluster/projects/nn2993k/timith/sw/nextsimdg` |
| `NEXTSIMDG_DIR` | `/cluster/projects/nn2993k/timith/nextsimdg` |
| `NEXTSIMDG_MODULES_ROOT` | `/cluster/projects/nn2993k/timith/sw/modules` |
| `NEXTSIMDG_HCW_MOD` | `hpc-container-wrapper/0.5.1-CPU` |
| `NEXTSIMDG_HTTP_PROXY` | `http://10.63.2.48:3128/` |

### Regridding: xESMF and pyresample

Both are included:
- **xESMF** is the usual choice for xarray-based ocean/climate work. It does
  conservative, bilinear and nearest remapping between curvilinear grids, handles masks,
  and works with dask. Use it for ERA5/IFS lat-lon and TOPAZ5 → model grid.
- **pyresample** (pytroll) is good for satellite swath → grid. **Gotcha for Arctic
  grids:** pass `reduce_data=False` to `kd_tree.resample_*`. The default pre-crops the
  source to the target's lon/lat bounding box, which breaks when the target contains
  the North Pole. In our check, 18,457 of 25,921 points on a 25 km EPSG:3413 grid came
  back masked without it.

nextsimdg's own `run/interpolators.py` uses scipy + pyproj, which also works here.

### First use: Copernicus Marine and CDS logins

```bash
module load nextsimdg
copernicusmarine login        # TOPAZ5 / SI TAC from the MDS
# ERA5: put your CDS API key in ~/.cdsapirc (see the CDS website)
```
