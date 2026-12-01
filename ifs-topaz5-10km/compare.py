"""Sanity checks for one start date.

    python compare.py --start 2026-11-29 ic     # initial state statistics vs TOPAZ5 on its own grid
    python compare.py --start 2026-11-29 runs   # latest CPU run vs latest GPU run, per field and day
"""

import argparse

import xarray as xr

from common import DATA_ROOT

FIELDS = ["cice", "hice", "hsnow", "sst", "sss"]


def compare_ic(data_dir, start):
    ours = xr.open_dataset(data_dir / f"init_10km_NH_border_{start}.nc")
    topaz = xr.open_dataset(sorted((data_dir / "raw").glob("topaz5_*.nc"))[-1]).sel(time=start).isel(depth=0, drop=True)
    topaz = topaz.assign(hice=topaz.sithick * topaz.siconc, hsnow=topaz.sisnthick * topaz.siconc).rename(
        siconc="cice", thetao="sst", so="sss"
    )
    ocean = ours.mask == 1
    print("initial state on ocean cells: min / mean / max, and the TOPAZ5 mean north of 66N for reference")
    for name in FIELDS:
        field = ours[name].where(ocean)
        arctic = field.where(ours.latitude >= 66)
        print(
            f"  {name:6s} {float(field.min()):9.3f} {float(field.mean()):9.3f} {float(field.max()):9.3f}"
            f"   >66N ours {float(arctic.mean()):8.3f} TOPAZ5 {float(topaz[name].sel(latitude=slice(66, 90)).mean()):8.3f}"
        )


def compare_runs(data_dir):
    cpu, gpu = (
        xr.open_dataset(sorted(data_dir.glob(f"run-{target}-*/ifs_topaz5.diagnostic.nc"))[-1])
        for target in ("cpu", "gpu")
    )
    fields = sorted(name for name in set(cpu.data_vars) & set(gpu.data_vars) if "time" in cpu[name].dims)
    days = min(cpu.sizes["time"], gpu.sizes["time"])
    for label, reduce in [("rms", lambda d, dims: (d**2).mean(dims) ** 0.5), ("max |.|", lambda d, dims: abs(d).max(dims))]:
        print(f"{label} of cpu - gpu per day")
        for name in fields:
            diff = reduce(cpu[name].isel(time=slice(days)) - gpu[name].isel(time=slice(days)), [d for d in cpu[name].dims if d != "time"])
            print(f"  {name:12s}", " ".join(f"{float(d):.1e}" for d in diff))


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--start", required=True)
    parser.add_argument("what", choices=["ic", "runs"])
    args = parser.parse_args()
    data_dir = DATA_ROOT / args.start
    compare_ic(data_dir, args.start) if args.what == "ic" else compare_runs(data_dir)


if __name__ == "__main__":
    main()
