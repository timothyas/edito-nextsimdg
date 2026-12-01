"""Download one IFS ENS member from ECMWF open data and write the atmospheric forcing file.

The file has the layout and names of the ERA5 forcing (ERA5Atmosphere), so neXtSIM-DG's
GeoreferencedInput interpolates the 0.25 degree lat/lon fields onto the model grid itself.
Accumulated fields (radiation, precipitation) are differenced between output steps into mean
rates, stamped at the end of each interval as in ERA5; step 0 takes the first interval's rate.
The forecast starts at 00 UTC on the start date and runs one day past the model stop.

Open data keeps the last ~4 days on data.ecmwf.int; older runs are in the AWS archive.

    python prep_ifs.py --start 2026-11-29 --days 10
"""

import argparse
from pathlib import Path

import cfgrib
import pandas as pd
import xarray as xr
from ecmwf.opendata import Client

from common import DATA_ROOT, GRID_FILE, PAD, TIME_ENCODING

PARAMS = ["2t", "2d", "msl", "10u", "10v", "ssrd", "strd", "sf", "tp"]
ACCUMULATED = {"ssrd": ("msdwswrf", 1.0), "strd": ("msdwlwrf", 1.0), "sf": ("msr", 1000.0), "tp": ("mtpr", 1000.0)}
MODEL_VARIABLES = ["t2m", "d2m", "msl", "msdwswrf", "msdwlwrf", "msr", "mtpr", "u10", "v10"]
MAX_STEP = 360


def forecast_steps(days):
    last = min(int((pd.Timedelta(days=days) + PAD) / pd.Timedelta(hours=1)), MAX_STEP)
    return [*range(0, min(last, 144) + 1, 3), *range(150, last + 1, 6)]


def download(start, days, member, raw_dir):
    target = raw_dir / f"ifs_enfo_pf{member:02d}_{start:%Y%m%d}00_{days}d.grib2"
    if not target.exists():
        recent = pd.Timestamp.now(tz="UTC").tz_localize(None) - start < pd.Timedelta(days=3)
        Client(source="ecmwf" if recent else "aws").retrieve(
            date=f"{start:%Y-%m-%d}",
            time=0,
            stream="enfo",
            type="pf",
            number=member,
            step=forecast_steps(days),
            param=PARAMS,
            target=str(target),
        )
    return target


def to_forcing(grib, min_latitude):
    levels = ["heightAboveGround", "meanSea", "surface", "number"]
    ifs = xr.merge([ds.drop_vars(levels, errors="ignore") for ds in cfgrib.open_datasets(str(grib))], compat="override")
    ifs = ifs.sel(latitude=slice(90, min_latitude))

    interval = ifs.valid_time.diff("step").dt.total_seconds()
    rates = {
        name: (ifs[param].diff("step") * factor / interval).reindex(step=ifs.step).bfill("step")
        for param, (name, factor) in ACCUMULATED.items()
    }
    ifs = ifs.drop_vars(list(ACCUMULATED)).assign(rates)
    ifs = ifs.swap_dims(step="valid_time").drop_vars(["step", "time"]).rename(valid_time="time")
    return ifs[MODEL_VARIABLES].astype("f4").transpose("time", "latitude", "longitude")


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--start", required=True, help="first model day, YYYY-MM-DD (forecast base time 00 UTC)")
    parser.add_argument("--days", type=int, default=10, help="forecast length in days")
    parser.add_argument("--member", type=int, default=1, help="ENS perturbed member number (1-50)")
    parser.add_argument("--data-dir", type=Path, help=f"default: {DATA_ROOT}/<start>")
    args = parser.parse_args()

    data_dir = args.data_dir or DATA_ROOT / args.start
    raw_dir = data_dir / "raw"
    raw_dir.mkdir(parents=True, exist_ok=True)
    start = pd.Timestamp(args.start)

    grib = download(start, args.days, args.member, raw_dir)
    min_latitude = float(xr.open_dataset(GRID_FILE).latitude.min()) - 2
    ifs = to_forcing(grib, min_latitude)
    ifs.attrs = {"source": f"ECMWF IFS ENS open data, member {args.member}, base time {start:%Y-%m-%d} 00 UTC"}
    assert not any(ifs[v].isnull().any() for v in MODEL_VARIABLES), "NaNs in IFS forcing"

    last = pd.Timestamp(ifs.time.values[-1])
    out = data_dir / f"IFS_{start:%Y-%m-%d}_{last:%Y-%m-%d}.nc"
    ifs.to_netcdf(out, encoding=TIME_ENCODING)
    print(f"wrote {out}: {dict(ifs.sizes)}, {ifs.time.values[0]} .. {ifs.time.values[-1]}")


if __name__ == "__main__":
    main()
