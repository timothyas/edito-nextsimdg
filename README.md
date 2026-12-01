# neXtSIM-DG on EDITO

The goal of this work is to port neXtSIM-DG to EDITO, so that, via the online
portal, users can run stand alone sea ice forecasts given a forecast date.
The model will be implemented as
a container on EDITO, tested with NRT inputs and validated with a subset of
the QuID metrics.


## Technical resources requested on EDITO

Expected, these are to be confirmed
* One GPU and 16 CPUs with 12 GB RAM for running the model
* 16 CPUs with 12 GB RAM for DA


## Inputs needed by this application

* IFS ECMWF analyses and forecasts
* SI TAC data from the MDS.
* ARC MFC TOPAZ5 forecasts

## Model notes

* **netCDF forcing file compression.** The model re-reads forcing on the host at
  every new forcing interval. The 25 km GPU run took
  19 min with zlib-compressed, chunked ERA5 files, instead of 58 s when uncompressed
  (see `era5-topaz4-25km/README.md`).
* **GPU runs are not bit-reproducible.** Two runs with identical inputs differ by up to
  ~0.2 in sea ice concentration after one day and ~0.6 after ten, about as much as CPU
  vs GPU. Compare a change against the spread between repeat runs, not against zero.

## References

* About EDITO: https://www.edito.eu/european-digital-twin-ocean-about/
* EDITO Platform: https://dive.edito.eu/
* EDITO Documentation for Publishing On and Contributing To EDITO:
  https://help.edito.eu/en/collections/18006026-publish-and-contribute-to-edito
* Clone of neXtSIM-DG source code: $WORK/nextsimdg
* neXtSIM-DG GitHub Repository: https://github.com/nextsimhub/nextsimdg
* neXtSIM-DG Documentation: https://nextsim-dg.readthedocs.io/en/latest/index.html
