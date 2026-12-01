# IFS / TOPAZ5 10km
## IFS ENS atmospheric forcing, TOPAZ5 ocean forcing, and TOPAZ5 sea-ice initial conditions

A 10-day neXtSIM-DG forecast on a 10 km Northern Hemisphere grid.

The model runs on a new 10 km grid: EPSG:3413, 705×685 cells, covering all TOPAZ5 ocean
north of 50°N, closed border. It is initialised from TOPAZ5 on the start date and forced by
3–6-hourly IFS and daily TOPAZ5. Everything is driven by a start date:

```bash
sbatch slurm/00-grid.slurm                  # once: 10 km grid + land mask
sbatch slurm/01-prep.slurm   2026-11-29     # download + forcing + initial state (+ IC check)
sbatch slurm/03-run-gpu.slurm 2026-11-29    # 10 days, one GH200
sbatch slurm/02-run-cpu.slurm 2026-11-29 2  # CPU build, 16 OpenMP threads (slow: see below)
module load nextsimdg && python compare.py --start 2026-11-29 runs
```

All steps take an optional forecast length in days as a second argument (default 10).
Data goes to `${PROJECTWORK}/edito-nextsim/ifs-topaz5-10km/<start>/`:

| file | made by | what |
|---|---|---|
| `../grid/grid_10km_NH_border.nc` | `make_grid.py` | grid geometry, mask, ocean fraction |
| `raw/topaz5_*.nc`, `raw/ifs_enfo_*.grib2` | prep scripts | cached downloads (re-runs skip them) |
| `IFS_<start>_<end+1d>.nc` | `prep_ifs.py` | atmospheric forcing |
| `TOPAZ5_<start-1d>_<end+1d>.nc` | `prep_topaz5.py` | ocean forcing |
| `init_10km_NH_border_<start>.nc` | `prep_topaz5.py` | initial state |
| `run-{cpu,gpu}-<jobid>/` | `slurm/run-nextsim.sh` | rendered `config.cfg`, model output, `gpu-usage.csv` |

## How this differs from `../era5-topaz4-25km`

**Grid** (`make_grid.py`). SASIP only publishes 25 km grids, so this one is built with upstream's
`run/projection.py` using the same projection (`PolarStereoProjection(epsg=3413).make_grid`).
The extent is x −3450…3600 km, y −4150…2700 km (cell edges), the box around all
TOPAZ5 ocean north of 50°N.

The mask comes from TOPAZ5's own ocean mask (`model_depth`), conservatively regridded with
xESMF:
- ocean where the ocean fraction is > 0.5
- ocean patches smaller than 50 cells removed
- border closed

Bering and Okhotsk are cut at 50°N, where TOPAZ5's data stops.

**Ocean and initial state** (`prep_topaz5.py`, copied from `prep_topaz4.py`). The source is the CMEMS
`cmems_mod_arc_phy_anfc_6km_detided_P1D-m` (`ARCTIC_ANALYSISFORECAST_PHY_002_001`), from
2024-07-19 to today + 10 days. It's the regular 0.08°×0.0625° lat/lon part, with the same
variable names and units as TOPAZ4. The land fill, the initial-state mapping and
`initMaker` writing are unchanged.

Note: forecasts are not publicly archived, so we run with ocean analysis as forcing.

**Atmosphere** (`prep_ifs.py`). The source is ECMWF open data, IFS ENS 00 UTC, **one perturbed
member** (`--member`, default 1), 0.25°.
- Steps are 0–144 h every 3 h, then every 6 h to 24·days+24 h (about 0.2 GB of GRIB).
- The file uses the `ERA5Atmosphere` names and layout, so the model config only changes file
  names.
- Accumulated fields (`ssrd strd sf tp`) are differenced into mean rates over each output
  interval, stamped at the interval end as in ERA5. Step 0 takes the first interval's rate.
- No padding before the start is needed: the base time is the model start.

Note: The ENS mean or control isn't used:
- Current open data carries no control member, only `pf`.
- The 51-member mean would mean downloading about 20–30 GB per forecast.
- January 2025 archived controls lack `sf`.

HRES (`stream=oper`) has every field and is an alternative deterministic source.

**Model setup** (`config_ifs_topaz5.cfg.in`). Same modules as 25 km. The time step drops from
15 to 10 min and `BBMDynamics.nsteps` goes from 120 to 200. That makes the BBM sub-step 3 s
instead of 7.5 s, scaled with the grid spacing. Not yet tuned.

## Credentials

- **TOPAZ5:** `copernicusmarine login` (shared with the 25 km setup).
- **IFS open data:** none (CC BY 4.0, attribute ECMWF).

## Resource usage

Measured on Olivia on 2026-11-30, for start date 2026-11-29 and a 10-day forecast, from the job
logs in `slurm/logs/`:
- each prep step runs under `/usr/bin/time -v`
- runs end with `sacct`/`seff`
- GPU runs log `nvidia-smi` every 30 s to `run-gpu-*/gpu-usage.csv`

The model grid has 705×685 = 483k cells, 210k of them ocean.

| step | wall time | CPUs requested → used | peak RAM | GPU memory | disk at end of step (cumulative) |
|---|---|---|---|---|---|
| `00-grid` (once) | 1.3 min | 8 → ~1 | 6.2 GB | – | 23 MB (shared by all forecasts) |
| `prep_topaz5.py` (download + forcing + IC) | 2.7 min | 8 → 1 | 3.3 GB | – | 2.2 GB |
| `prep_ifs.py` (download + forcing) | 2.0 min (16 s cached) | 8 → 1 | 3.0 GB | – | 3.2 GB |
| `03-run-gpu`, 10 days, one GH200 | **7.7 min** (~45 s per model day) | 16 → ~1.4 | 8.4 GB | **5.8 GB** of 96 GB, 0–95 % util | 3.8 GB |
| `02-run-cpu`, 2 days, 16 OpenMP threads | 30 min (≈ 2.5 h for 10 days) | 16 → 15.3 | 6.0 GB | – | +0.27 GB |

**Disk footprint per forecast.** The downloads are kept whole in `raw/`. The prepared
forcing is written as new files next to them, so the footprint is the sum of both.
Measured from scratch on 2026-12-01 (job 3230462, `du` every 2 s): disk use only grows,
nothing is staged in `$TMPDIR` or `~/.cache`, and the peak equals the final total.

| file | size | kind |
|---|---|---|
| `raw/topaz5_*.nc` | 1.25 GB | download: TOPAZ5 ≥ 50°N, surface, 13 days |
| `raw/ifs_enfo_*.grib2` | 0.29 GB | download: one global IFS member |
| `TOPAZ5_*.nc` | 0.90 GB | prepared ocean forcing |
| `IFS_*.nc` | 0.72 GB | prepared atmospheric forcing (cropped to ≥ 28°N) |
| `init_*.nc` | 54 MB | initial state |
| `run-gpu-*/` | 0.56 GB | daily output 0.36 GB + one restart 0.2 GB |
| **total** | **3.8 GB** | peak; 2.2 GB if `raw/` is deleted after prep, 0.56 GB if only the run is kept |

**Per forecast:**
- **Download:** 1.5 GB (TOPAZ5 1.25 GB, one IFS member 0.29 GB). The TOPAZ5 download
  grows with the forecast days available: it was 1.14 GB on 2026-11-30 and 1.25 GB a
  day later.
- **Disk:** 3.8 GB at peak (table above).
- **Prep:** about 5 minutes, serial, I/O and network bound.

**Recommended request for EDITO:**
- **Model (GPU):** one GPU with ≥ 8 GB of memory, **4 CPUs and 12 GB RAM**. A 10-day forecast
  takes under 10 minutes. The 16 CPUs in the top-level README estimate aren't needed for the
  GPU run; only about 1.4 cores are busy.
- **Model (CPU-only fallback):** 16 cores and 8 GB RAM, about 2.5 h per 10-day forecast
  (~38 core-hours).
- **Prep:** 2 CPUs and 8 GB RAM (the one-off grid build peaks at 6.2 GB), about 5 minutes.
- **Storage:** 5 GB of scratch per forecast (3.8 GB measured peak). Persistent storage is
  about 0.6 GB per archived forecast plus 23 MB for the grid.

The model parameters aren't tuned yet: 10 min time step and 200 BBM sub-steps. A shorter step
would scale the run time proportionally.

CPU and GPU runs diverge locally: after 2 days the RMS differs by 0.025 in concentration and
0.05 m in thickness, with local maxima up to 0.8 and 2.4 m. That's larger than round-off. It's
most likely BBM damage amplifying small differences, but we haven't checked it against the
25 km CPU/GPU comparison.

## Remaining Issues to be Revisited

* Get a neXtSIM expert's eyes on the domain and output
* Should we run with ensemble mean forcing, or single ENS member?
* Mention caveat about how we use analysis for historical dates, forecast for
  most recent dates
* Tune the time step size, this first one was just a guess
* Diagnostic choices:
    * Current fields: `hice cice hsnow tsurf u v`
    * Current frequency: daily
* Hyperparameters:
    * `MIN_OCEAN_FRACTION = 0.5`. A cell is ocean if more than half is ocean in
      TOPAZ5. This determines coastlines cell by cell.
    * `MIN_BASIN = 50`. The number of grid cells represented by the model.
      Anything smaller than this is cutoff, but majority of these are cutoff
      anyway at 10km.
