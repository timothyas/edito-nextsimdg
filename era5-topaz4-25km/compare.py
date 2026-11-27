"""Sanity checks for one start date.

    python compare.py --start 2010-01-01 ic     # our TOPAZ4 initial state vs SASIP's (2010-01-01 only)
    python compare.py --start 2010-01-01 runs   # latest CPU run vs latest GPU run, per field and day
"""

import argparse

import xarray as xr

from common import DATA_ROOT, GRID_DIR

FIELDS = ["cice", "hice", "hsnow", "sst", "sss"]


def compare_ic(data_dir, start):
    ours = xr.open_dataset(data_dir / f"init_25km_NH_border_{start}.nc")
    ocean = ours.mask == 1
    print("our initial state (ocean cells): min / mean / max")
    for name in FIELDS:
        field = ours[name].where(ocean)
        print(f"  {name:6s} {float(field.min()):9.3f} {float(field.mean()):9.3f} {float(field.max()):9.3f}")

    if start != "2010-01-01":
        return
    sasip = xr.open_dataset(GRID_DIR / "init_25km_NH_border.nc", group="data")
    print("vs SASIP init (also TOPAZ4 on 2010-01-01; their snow is zero): mean diff / max |diff|")
    for name in FIELDS:
        diff = (ours[name] - sasip[name].values).where(ocean)
        print(f"  {name:6s} {float(diff.mean()):9.3f} {float(abs(diff).max()):9.3f}")


def compare_runs(data_dir):
    cpu, gpu = (
        xr.open_dataset(sorted(data_dir.glob(f"run-{target}-*/era5_topaz4.diagnostic.nc"))[-1])
        for target in ("cpu", "gpu")
    )
    fields = sorted(name for name in set(cpu.data_vars) & set(gpu.data_vars) if "time" in cpu[name].dims)
    for label, reduce in [("rms", lambda d, dims: (d**2).mean(dims) ** 0.5), ("max |.|", lambda d, dims: abs(d).max(dims))]:
        print(f"{label} of cpu - gpu per day")
        for name in fields:
            diff = reduce(cpu[name] - gpu[name], [d for d in cpu[name].dims if d != "time"])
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
