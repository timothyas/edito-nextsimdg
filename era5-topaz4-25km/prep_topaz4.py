"""Download TOPAZ4 daily reanalysis; write the ocean forcing file and the initial state.

Forcing: neXtSIM-DG's GeoreferencedInput regrids the native lat/lon TOPAZ4 fields itself,
so this keeps the surface level, fills land so coastal interpolation never sees NaN, and
pads one day either side.

Initial state: TOPAZ4 ice and ocean on the start day, regridded with xESMF onto the 25 km
NH model grid (SASIP's init_25km_NH_border.nc), mapped as in upstream's former
run/make_initNH.py (with its snow bug fixed), and written by upstream's own initMaker
(run/make_init_base.py) so the file matches the pinned model's restart format.

    python prep_topaz4.py --start 2010-01-01 --days 10
"""

import argparse
import os
import sys
import urllib.request
from pathlib import Path

import copernicusmarine
import pandas as pd
import xarray as xr
import xesmf

from common import DATA_ROOT, GRID_DIR, SASIP_URL, padded_dates

DATASET_ID = "cmems_mod_arc_phy_my_topaz4_P1D-m"  # ARCTIC_MULTIYEAR_PHY_002_003, regular lat/lon
OCEAN = ["thetao", "so", "mlotst", "vxo", "vyo", "zos"]  # names in TOPAZOcean.hpp
ICE = ["siconc", "sithick", "sisnthick"]
CURRENTS = ["vxo", "vyo"]
CICE_MIN, HICE_MIN = 1e-12, 0.01  # m; below either, no ice (as in upstream make_initNH.py)
SALINITY_TO_FREEZING = -0.055  # degC per psu


def download(first, last, raw_dir):
    target = raw_dir / f"topaz4_{first:%Y%m%d}_{last:%Y%m%d}.nc"
    if not target.exists():
        copernicusmarine.subset(
            dataset_id=DATASET_ID,
            variables=OCEAN + ICE,
            minimum_latitude=50,
            maximum_latitude=90,
            minimum_depth=0,
            maximum_depth=1,
            start_datetime=f"{first:%Y-%m-%d}T00:00:00",
            end_datetime=f"{last:%Y-%m-%d}T00:00:00",
            output_directory=raw_dir,
            output_filename=target.name,
        )
    return xr.open_dataset(target).isel(depth=0, drop=True)


def fill_land(field):
    """Nearest ocean value along longitude, then latitude: crude, but only coasts matter."""
    return field.ffill("longitude").bfill("longitude").ffill("latitude").bfill("latitude")


def write_forcing(topaz, out):
    forcing = topaz[OCEAN]
    forcing = forcing.assign({v: forcing[v].fillna(0) for v in CURRENTS})
    forcing = forcing.assign({v: fill_land(forcing[v]) for v in set(OCEAN) - set(CURRENTS)})
    assert not any(forcing[v].isnull().any() for v in OCEAN), "NaNs left in TOPAZ4 forcing"
    forcing = forcing.transpose("time", "latitude", "longitude")
    forcing.to_netcdf(out, encoding={"time": {"units": "hours since 1970-01-01T00:00:00Z", "dtype": "f8"}})
    print(f"wrote {out}: {dict(forcing.sizes)}, {forcing.time.values[0]} .. {forcing.time.values[-1]}")


def model_grid(grid_file):
    if not grid_file.exists():
        grid_file.parent.mkdir(parents=True, exist_ok=True)
        urllib.request.urlretrieve(f"{SASIP_URL}/{grid_file.name}", grid_file)
    return xr.open_dataset(grid_file, group="data")


def initial_state(topaz, start, grid):
    """TOPAZ4 on the start day on the model grid, mapped to neXtSIM-DG's prognostic fields."""
    day = topaz.sel(time=start)
    source = day[["thetao", "so"] + ICE].assign(mask=day.thetao.notnull())
    source = source.assign({v: source[v].fillna(0) for v in ICE}).rename(longitude="lon", latitude="lat")
    target = xr.Dataset(coords={"lon": grid.longitude, "lat": grid.latitude})
    on_grid = xesmf.Regridder(source, target, "bilinear", periodic=True, extrap_method="nearest_s2d")(source)

    is_ice = (on_grid.siconc >= CICE_MIN) & (on_grid.sithick >= HICE_MIN)
    cice = on_grid.siconc.where(is_ice, 0).clip(0, 1)
    return {
        "cice": cice,
        "hice": (on_grid.sithick * cice).where(is_ice, 0),  # ice-mean -> cell-mean
        "hsnow": (on_grid.sisnthick * cice).where(is_ice, 0),
        "sss": on_grid.so,
        "sst": on_grid.thetao.where(~is_ice, SALINITY_TO_FREEZING * on_grid.so),
    }


def write_initial_state(fields, grid, start, out):
    sys.path.insert(0, str(Path(os.environ["NEXTSIMDG_DIR"]) / "run"))
    from make_init_base import initMaker

    ny, nx = grid.mask.shape
    init = initMaker(str(out))
    init._init_vars_and_file(ny, nx)
    nc = init._ncFile
    node_lon, node_lat = grid.coords_.isel(ncoords=0).values, grid.coords_.isel(ncoords=1).values
    nc.createVariable("coords", "f8", init._coord_dims)[:] = grid.coords_.values
    nc.createVariable("longitude", "f8", init._field_dims)[:] = grid.longitude.values
    nc.createVariable("latitude", "f8", init._field_dims)[:] = grid.latitude.values
    rlat, rlon = init._rotate_pole_to_greenland(node_lat, node_lon)
    nc.createVariable("grid_azimuth", "f8", init._field_dims)[:] = init._grid_angle(rlon, rlat)
    time_meta = nc.createVariable("time_meta", "i8")
    time_meta[:] = int(start.timestamp())
    time_meta.units = "seconds since 1970-01-01T00:00:00Z"
    formatted = nc.createVariable("formatted", str)
    formatted.format = "%Y-%m-%dT%H:%M:%SZ"
    formatted[0] = f"{start:%Y-%m-%dT%H:%M:%SZ}"

    init.mask = grid.mask.values
    for name, field in fields.items():
        setattr(init, name, field.values)
    del init  # initMaker writes the fields (with land masking) when it goes out of scope
    print(f"wrote {out}")


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--start", required=True, help="first model day, YYYY-MM-DD")
    parser.add_argument("--days", type=int, default=10, help="forecast length in days")
    parser.add_argument("--data-dir", type=Path, help=f"default: {DATA_ROOT}/<start>")
    parser.add_argument("--grid", default="init_25km_NH_border.nc", help=f"SASIP grid file, cached in {GRID_DIR}")
    args = parser.parse_args()

    data_dir = args.data_dir or DATA_ROOT / args.start
    (data_dir / "raw").mkdir(parents=True, exist_ok=True)
    first, last = padded_dates(args.start, args.days)
    topaz = download(first, last, data_dir / "raw")

    write_forcing(topaz, data_dir / f"TOPAZ4_{first:%Y-%m-%d}_{last:%Y-%m-%d}.nc")

    grid = model_grid(GRID_DIR / args.grid).rename(coords="coords_")
    start = pd.Timestamp(args.start)
    fields = initial_state(topaz, start, grid)
    write_initial_state(fields, grid, start, data_dir / f"{Path(args.grid).stem}_{args.start}.nc")


if __name__ == "__main__":
    main()
