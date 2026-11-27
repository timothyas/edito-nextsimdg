"""Sanity check of the `nextsimdg` Python environment.

Imports every package, regrids a synthetic lat-lon field onto a 25 km north polar
stereographic grid with xESMF and pyresample, and runs one of neXtSIM-DG's own
initial-condition scripts.

    module load nextsimdg
    python environment/olivia/check-nextsimdg-env.py
"""

import importlib
import os
import subprocess
import sys
import tempfile
from pathlib import Path

PACKAGES = [
    "numpy", "scipy", "xarray", "pandas", "cf_xarray", "cftime", "netCDF4", "h5netcdf",
    "zarr", "dask", "flox", "bottleneck", "fsspec", "pyproj", "shapely", "rasterio",
    "skimage", "cartopy", "esmpy", "xesmf", "pyresample", "copernicusmarine", "cdsapi",
    "ecmwf.opendata", "cfgrib", "eccodes", "matplotlib", "cmocean", "IPython", "pytest",
]

for name in PACKAGES:
    module = importlib.import_module(name)
    print(f"{name:18s} {getattr(module, '__version__', 'ok')}")

import numpy as np
import pyproj
import pyresample
import xarray as xr
import xesmf

source = xr.Dataset(coords={"lat": np.arange(40, 90.01, 0.25), "lon": np.arange(-180, 180, 0.25)})
source["field"] = np.cos(np.deg2rad(source.lat)) * np.sin(np.deg2rad(source.lon))

xy = np.arange(-2_000_000, 2_000_001, 25_000.0)
target = xr.Dataset(coords={"y": xy, "x": xy})
to_lonlat = pyproj.Transformer.from_crs("EPSG:3413", "EPSG:4326", always_xy=True)
lon, lat = to_lonlat.transform(*np.meshgrid(target.x, target.y))
target.coords["lon"] = (("y", "x"), lon)
target.coords["lat"] = (("y", "x"), lat)

bilinear = xesmf.Regridder(source, target, "bilinear", periodic=True)(source.field)
assert bool(bilinear.notnull().all()), "xESMF bilinear left NaNs on the target grid"

source_lon, source_lat = xr.broadcast(source.lon, source.lat)
# reduce_data=False: pyresample's default pre-crops the source to the target's lon/lat
# bounding box, which breaks for target grids containing the pole (most of an Arctic
# grid then comes back masked).
nearest = xr.DataArray(
    pyresample.kd_tree.resample_nearest(
        pyresample.geometry.GridDefinition(lons=source_lon.T.values, lats=source_lat.T.values),
        source.field.values,
        pyresample.geometry.GridDefinition(lons=lon, lats=lat),
        radius_of_influence=50_000,
        fill_value=None,
        reduce_data=False,
    ),
    coords=target.coords,
    dims=("y", "x"),
)
assert bool(nearest.notnull().all()), "pyresample nearest left gaps on the target grid"
max_diff = float(abs(bilinear - nearest).max())
assert max_diff < 0.05, f"xESMF and pyresample disagree by {max_diff}"
print(f"regridding OK: {target.sizes['y']}x{target.sizes['x']} EPSG:3413 grid, max |xesmf - pyresample| = {max_diff:.4f}")

nextsimdg_run = Path(os.environ["NEXTSIMDG_DIR"]) / "run"
with tempfile.TemporaryDirectory() as tmp:
    subprocess.run([sys.executable, nextsimdg_run / "make_init_benchmark.py"], cwd=tmp, check=True)
    init = xr.open_dataset(Path(tmp) / "init_benchmark_32x32.nc")
    print(f"make_init_benchmark.py OK: data variables {sorted(init.data_vars)}")

print("nextsimdg env check OK")
