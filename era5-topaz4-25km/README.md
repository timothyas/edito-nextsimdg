# ERA5 / TOPAZ4 25km
## ERA5 Atmospheric forcing, TOPAZ4 Ocean Forcing, and TOPAZ4 Sea-Ice Initial Conditions

Get a realistic 10-day neXtSIM forecast running with ERA5 and TOPAZ4 forcing,
which should work with little friction.

The model runs on the 25 km Northern Hemisphere grid (154×121, 61–90°N, closed border).
It is initialised from TOPAZ4 on the start date and forced by hourly ERA5 and daily
TOPAZ4. Everything is driven by a start date:

```bash
cd era5-topaz4-25km
sbatch slurm/01-prep.slurm   2010-01-01      # download + forcing + initial state (+ IC check)
sbatch slurm/02-run-cpu.slurm 2010-01-01     # 10 days, CPU build, 16 OpenMP threads
sbatch slurm/03-run-gpu.slurm 2010-01-01     # 10 days, one GH200
module load nextsimdg && python compare.py --start 2010-01-01 runs
```

All steps take an optional forecast length in days as a second argument (default 10).
Data goes to `/cluster/work/projects/nn2993k/timith/edito-nextsim/era5-topaz4-25km/<start>/`
(override with `ERA5_TOPAZ4_DATA`):

| file | made by | what |
|---|---|---|
| `raw/era5_*`, `raw/topaz4_*.nc` | prep scripts | cached downloads (re-runs skip them) |
| `ERA5_<start-1d>_<end+1d>.nc` | `prep_era5.py` | atmospheric forcing |
| `TOPAZ4_<start-1d>_<end+1d>.nc` | `prep_topaz4.py` | ocean forcing |
| `init_25km_NH_border_<start>.nc` | `prep_topaz4.py` | initial state |
| `run-{cpu,gpu}-<jobid>/` | `slurm/run-nextsim.sh` | rendered `config.cfg` + model output |
| `../grid/init_25km_NH_border.nc` | `prep_topaz4.py` | SASIP grid template, downloaded once |

## How it works

**Forcing needs no regridding.** At the pinned commit, neXtSIM-DG's default forcing reader
(`Nextsim::GeoreferencedInput`, `core/src/modules/InputModule`) reads files on their native
lon/lat grids. It interpolates bilinearly in space and linearly in time onto the model
grid, and rotates vectors (with a fix for ERA5's pole row). The prep scripts therefore
only:
- rename variables to what `ERA5Atmosphere.hpp` / `TOPAZOcean.hpp` expect
  - ERA5: `t2m d2m msl msdwswrf msdwlwrf msr mtpr u10 v10`
  - TOPAZ: `thetao so mlotst vxo vyo zos`
  - plus coordinates `longitude`, `latitude`, `time`
- keep variables strictly (time, lat, lon), so TOPAZ is reduced to its surface level
- write `time` as `hours since 1970-01-01T00:00:00Z`
- pad one day either side, since the reader needs a time on both sides of every model time
- for TOPAZ, fill land so the coastal bilinear stencil never sees NaN: currents → 0,
  scalars → nearest ocean value along longitude, then latitude

**Sources.**
- **ERA5:** `reanalysis-era5-single-levels`, hourly, north of 50°N, via `cdsapi`. The new CDS
  names the mean-rate fields `avg_*`, so they're renamed back to `msdwswrf` etc.
- **TOPAZ4:** CMEMS `cmems_mod_arc_phy_my_topaz4_P1D-m` (`ARCTIC_MULTIYEAR_PHY_002_003`,
  daily from 1991), the regular 0.125° lat/lon part, where `vxo`/`vyo` are
  eastward/northward. This is the reanalysis; ARC MFC TOPAZ5 forecasts will be the
  operational equivalent.

**Initial state.** TOPAZ4 on the start day, regridded with xESMF (bilinear, nearest-neighbour
extrapolation at coasts) onto the model grid. The field mapping is taken from upstream's
former `run/make_initNH.py`, which made SASIP's `init_25km_NH*.nc`:
- no ice where `siconc < 1e-12` or `sithick < 0.01 m`
- `hice = sithick·cice` and `hsnow = sisnthick·cice` (ice-mean → cell-mean thickness)
- `sss = so`; `sst = thetao` in open water and the freezing point `−0.055·sss` under ice
- ice at rest; `damage = 1`

The file is written by upstream's own `initMaker` (`$NEXTSIMDG_DIR/run/make_init_base.py`),
so it has the flat layout the pinned model reads. The grid geometry comes from SASIP's
`init_25km_NH_border.nc` (node coordinates, element lon/lat, land mask). `grid_azimuth` is
recomputed with upstream's `_grid_angle`, which gives radians where SASIP's older file has
degrees. That doesn't matter: the pinned model only passes `grid_azimuth` through to
restarts, and vector rotation uses the node coordinates.

Check for 2010-01-01 (`compare.py ic`), ocean cells, ours vs SASIP:
- concentration: mean 0.956 vs 0.932
- thickness: mean +0.16 m
- SST: mean within 0.04 °C
- snow: now non-zero (mean 0.16 m)

The large maximum differences are local, at coasts and the mask edge.

`make_initNH.py` has a bug, `hsnow *= noice`, that keeps snow only where there is **no**
ice. That's why SASIP's 2010-01-01 file has zero snow everywhere; we use `is_ice`.

**Why not SASIP's ready-made forcing?** Their `25km_NH.{ERA5,TOPAZ4}_*` files are in an
older pre-regridded layout (`mld sss sst u v` in groups, time without units), which the
pinned model no longer reads.

**Model setup** (`config_era5_topaz4.cfg.in`, after upstream `run/config_june23.cfg`):
- BBM dynamics, Winton thermodynamics, `ERA5Atmosphere` and `TOPAZOcean`
- 15-minute time step
- daily output of `hice cice hsnow tsurf u v`

BBM has a Kokkos kernel, so the CPU and GPU runs use the same config.

## Credentials

- **ERA5:** a CDS account, the API key in `~/.cdsapirc`, **and** the dataset licence accepted
  under "Manage licences" at
  <https://cds.climate.copernicus.eu/datasets/reanalysis-era5-single-levels?tab=download#manage-licences>.
  Without the licence, CDS answers `403 ... required licences not accepted`.
- **TOPAZ4:** `copernicusmarine login` (once, with `module load nextsimdg`).

## Choices to revisit

| choice | current | where |
|---|---|---|
| forecast length | 10 days | `--days` / slurm 2nd arg |
| forcing domain | north of 50°N (the grid spans 61–90°N) | `AREA`, `minimum_latitude` |
| time padding | 1 day either side | `common.PAD` |
| grid | closed border (`init_25km_NH_border.nc`, upstream's default since `69ccec99`); open: `--grid init_25km_NH.nc` | `prep_topaz4.py --grid` |
| coastal fill of TOPAZ forcing | currents 0, scalars nearest along lon then lat | `fill_land` |
| no-ice thresholds | `cice < 1e-12` or `hice < 0.01 m` | `CICE_MIN`, `HICE_MIN` |
| initial ice velocity, damage | 0, 1 | `initMaker` defaults |
| dynamics, time step | BBM, 15 min | `config_era5_topaz4.cfg.in` |
| output | daily `hice cice hsnow tsurf u v` | `config_era5_topaz4.cfg.in` |

## GPU performance: compressed vs uncompressed ERA5

The first 25 km GPU runs were slower than the 10 km one. The cause was the ERA5 forcing file: it
kept the zlib compression and chunking of the CDS download. The model reads
forcing on the host whenever it enters a new hourly interval, so each read decompresses far more
data than it needs. `prep_era5.py` now writes the file uncompressed (`drop_encoding()`). Both runs
below are 10 days from 2010-01-01 on one GH200, with identical forcing values:

| 10-day GPU run | compressed ERA5 (job 3223908) | uncompressed ERA5 (job 3225580) |
|---|---|---|
| model wall time | 19 min | **58 s** |
| mean GPU utilisation | ~2 % | 25 % |
| peak GPU memory | 795 MiB | 795 MiB |
| peak host RAM | 1.7 GB | 2.5 GB |
| ERA5 forcing file | 0.84 GB | 2.6 GB |

GPU runs are not bit-reproducible: two runs with identical inputs differ by up to 0.18 in `cice`
after one day and 0.6 after ten, about as much as CPU vs GPU.
