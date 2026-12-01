"""Build the 10 km Northern Hemisphere model grid and its land mask (run once).

The grid is a regular 10 km grid in EPSG:3413 (the projection of the 25 km NH grid), made
with upstream's run/projection.py, and spans all TOPAZ5 ocean north of 50 degN. A cell is
ocean when more than half of it is TOPAZ5 ocean (conservative regridding); ocean patches
smaller than MIN_BASIN cells are dropped and the outer border is closed.

    python make_grid.py
"""

import os
import sys
from pathlib import Path

import copernicusmarine
import numpy as np
import xarray as xr
import xesmf
from scipy import ndimage

from common import GRID_FILE, TOPAZ5_DATASET

DX = 10e3
EXTENT = dict(xmin=-3450e3, xmax=3600e3, ymin=-4150e3, ymax=2700e3)  # outer edges, EPSG:3413 m
MIN_OCEAN_FRACTION = 0.5
MIN_BASIN = 50  # cells


def polar_stereo_grid():
    sys.path.insert(0, str(Path(os.environ["NEXTSIMDG_DIR"]) / "run"))
    from projection import PolarStereoProjection

    grid = PolarStereoProjection(epsg=3413).make_grid(dx=DX, **EXTENT)
    cells, nodes = ("y", "x"), ("y_vertex", "x_vertex")
    return xr.Dataset(
        {
            "longitude": (cells, grid.lon),
            "latitude": (cells, grid.lat),
            "node_longitude": (nodes, grid.lon_corner),
            "node_latitude": (nodes, grid.lat_corner),
        },
        coords={"x": ("x", grid.x), "y": ("y", grid.y)},
        attrs={"crs": "EPSG:3413", "dx_m": DX},
    )


def topaz5_ocean():
    depth = copernicusmarine.open_dataset(dataset_id=TOPAZ5_DATASET, variables=["model_depth"]).model_depth
    ocean = depth.notnull().astype("f8").rename(longitude="lon", latitude="lat").load()
    edges = {
        name: np.concatenate([centres[:1] - step / 2, (centres[:-1] + centres[1:]) / 2, centres[-1:] + step / 2])
        for name, centres, step in [
            ("lon_b", ocean.lon.values, float(ocean.lon.diff("lon").mean())),
            ("lat_b", ocean.lat.values, float(ocean.lat.diff("lat").mean())),
        ]
    }
    edges["lat_b"] = edges["lat_b"].clip(-90, 90)
    return ocean.to_dataset(name="ocean").assign_coords(lon_b=edges["lon_b"], lat_b=edges["lat_b"])


def land_mask(grid):
    target = xr.Dataset(
        coords={
            "lon": grid.longitude,
            "lat": grid.latitude,
            "lon_b": grid.node_longitude,
            "lat_b": grid.node_latitude,
        }
    )
    source = topaz5_ocean()
    fraction = xesmf.Regridder(source, target, "conservative")(source.ocean)
    ocean = fraction > MIN_OCEAN_FRACTION

    basins, n_basins = ndimage.label(ocean.values)
    sizes = ndimage.sum(ocean.values, basins, index=np.arange(1, n_basins + 1))
    ocean = ocean.copy(data=np.isin(basins, 1 + np.flatnonzero(sizes >= MIN_BASIN)))

    interior = (ocean.x > ocean.x[0]) & (ocean.x < ocean.x[-1]) & (ocean.y > ocean.y[0]) & (ocean.y < ocean.y[-1])
    return (ocean & interior).astype("f8"), fraction


def main():
    grid = polar_stereo_grid()
    mask, fraction = land_mask(grid)
    grid = grid.assign(mask=mask.drop_vars(["lon", "lat"], errors="ignore"), ocean_fraction=fraction.drop_vars(["lon", "lat"], errors="ignore"))
    GRID_FILE.parent.mkdir(parents=True, exist_ok=True)
    grid.to_netcdf(GRID_FILE)
    print(f"wrote {GRID_FILE}: {dict(grid.sizes)}, {int(grid.mask.sum())} ocean cells ({float(grid.mask.mean()):.1%})")


if __name__ == "__main__":
    main()
