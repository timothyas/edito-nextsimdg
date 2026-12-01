"""Download ERA5 hourly surface fields and write the atmospheric forcing file neXtSIM-DG reads.

neXtSIM-DG's GeoreferencedInput interpolates the native 0.25 degree lat/lon grid onto the
model grid itself, so this only renames to the names ERA5Atmosphere expects, keeps
(time, latitude, longitude), and pads one day either side so every model time is
bracketed.

    python prep_era5.py --start 2010-01-01 --days 10
"""

import argparse
import zipfile
from pathlib import Path

import cdsapi
import pandas as pd
import xarray as xr

from common import DATA_ROOT, padded_dates

CDS_VARIABLES = [
    "2m_temperature",
    "2m_dewpoint_temperature",
    "mean_sea_level_pressure",
    "mean_surface_downward_short_wave_radiation_flux",
    "mean_surface_downward_long_wave_radiation_flux",
    "mean_snowfall_rate",
    "mean_total_precipitation_rate",
    "10m_u_component_of_wind",
    "10m_v_component_of_wind",
]
# new-CDS netCDF names -> names in neXtSIM-DG's ERA5Atmosphere.hpp
RENAME = {
    "valid_time": "time",
    "avg_sdswrf": "msdwswrf",
    "avg_sdlwrf": "msdwlwrf",
    "avg_tsrwe": "msr",
    "avg_tprate": "mtpr",
}
MODEL_VARIABLES = ["t2m", "d2m", "msl", "msdwswrf", "msdwlwrf", "msr", "mtpr", "u10", "v10"]
AREA = [90, -180, 50, 180]  # N, W, S, E


def download_month(month_days, raw_dir):
    """One CDS request per calendar month; returns the downloaded netCDF file(s)."""
    target = raw_dir / f"era5_{month_days[0]:%Y%m%d}_{month_days[-1]:%Y%m%d}"
    if not target.exists():
        cdsapi.Client().retrieve(
            "reanalysis-era5-single-levels",
            {
                "product_type": ["reanalysis"],
                "variable": CDS_VARIABLES,
                "year": [f"{month_days[0]:%Y}"],
                "month": [f"{month_days[0]:%m}"],
                "day": sorted({f"{d:%d}" for d in month_days}),
                "time": [f"{h:02d}:00" for h in range(24)],
                "area": AREA,
                "data_format": "netcdf",
                "download_format": "unarchived",
            },
            str(target),
        )
    # CDS returns a zip when the variables come from several streams (instant / mean rates)
    if zipfile.is_zipfile(target):
        unpacked = target.with_suffix(".d")
        with zipfile.ZipFile(target) as archive:
            archive.extractall(unpacked)
        return sorted(unpacked.glob("*.nc"))
    return [target]


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--start", required=True, help="first model day, YYYY-MM-DD")
    parser.add_argument("--days", type=int, default=10, help="forecast length in days")
    parser.add_argument("--data-dir", type=Path, help=f"default: {DATA_ROOT}/<start>")
    args = parser.parse_args()

    data_dir = args.data_dir or DATA_ROOT / args.start
    raw_dir = data_dir / "raw"
    raw_dir.mkdir(parents=True, exist_ok=True)
    first, last = padded_dates(args.start, args.days)

    days = pd.date_range(first, last, freq="D")
    files = [f for _, month in days.groupby(days.to_period("M")).items() for f in download_month(month, raw_dir)]

    era5 = xr.open_mfdataset(files, compat="override", coords="minimal", join="outer")
    era5 = era5.rename({k: v for k, v in RENAME.items() if k in era5.variables})
    missing = set(MODEL_VARIABLES) - set(era5.data_vars)
    assert not missing, f"ERA5 download lacks {missing}; got {sorted(era5.data_vars)}"
    era5 = (
        era5[MODEL_VARIABLES]
        .drop_vars(["number", "expver"], errors="ignore")
        .sel(time=slice(first, f"{last:%Y-%m-%d}T23:00"))
        .transpose("time", "latitude", "longitude")
        .drop_encoding()  # uncompressed: compressed chunks made the GPU run ~20x slower
    )

    out = data_dir / f"ERA5_{first:%Y-%m-%d}_{last:%Y-%m-%d}.nc"
    era5.to_netcdf(out, encoding={"time": {"units": "hours since 1970-01-01T00:00:00Z", "dtype": "f8"}})
    print(f"wrote {out}: {dict(era5.sizes)}, {era5.time.values[0]} .. {era5.time.values[-1]}")


if __name__ == "__main__":
    main()
