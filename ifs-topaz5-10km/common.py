"""Settings shared by the IFS / TOPAZ5 10 km grid, prep, run and compare scripts."""

import os
from pathlib import Path

import pandas as pd

DATA_ROOT = Path(os.environ.get("IFS_TOPAZ5_DATA", "/cluster/work/projects/nn2993k/timith/edito-nextsim/ifs-topaz5-10km"))
GRID_FILE = DATA_ROOT / "grid" / "grid_10km_NH_border.nc"
TOPAZ5_DATASET = "cmems_mod_arc_phy_anfc_6km_detided_P1D-m"  # ARCTIC_ANALYSISFORECAST_PHY_002_001, regular lat/lon
PAD = pd.Timedelta(days=1)
TIME_ENCODING = {"time": {"units": "hours since 1970-01-01T00:00:00Z", "dtype": "f8"}}


def padded_dates(start, days):
    """First and last forcing day: one day either side, so every model time is bracketed."""
    start = pd.Timestamp(start)
    return start - PAD, start + pd.Timedelta(days=days) + PAD
