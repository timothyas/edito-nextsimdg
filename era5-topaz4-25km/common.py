"""Settings shared by the ERA5 / TOPAZ4 prep, run and compare scripts."""

import os
from pathlib import Path

import pandas as pd

DATA_ROOT = Path(os.environ.get("ERA5_TOPAZ4_DATA", "/cluster/work/projects/nn2993k/timith/edito-nextsim/era5-topaz4-25km"))
GRID_DIR = DATA_ROOT / "grid"
SASIP_URL = "https://ige-meom-opendap.univ-grenoble-alpes.fr/thredds/fileServer/meomopendap/extract/SASIP/model-forcings/nextsim-dg"
PAD = pd.Timedelta(days=1)


def padded_dates(start, days):
    """First and last forcing day: one day either side, so every model time is bracketed."""
    start = pd.Timestamp(start)
    return start - PAD, start + pd.Timedelta(days=days) + PAD
