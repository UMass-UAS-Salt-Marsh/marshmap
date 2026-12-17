# Package index

## Processing sequence

The primary sequence of preparing data, building models, and making
maps. These functions normally spawn batch jobs on Unity via
[slurmcollie](https://github.com/UMassCDS/slurmcollie) (except for
`screen` which is intrinsically interactive), though you can run locally
with `local = TRUE`.

- [`gather()`](https://umass-uas-salt-marsh.github.io/marshmap/reference/gather.md)
  : Gather and prepare GIS data from data sources
- [`make_water_polys()`](https://umass-uas-salt-marsh.github.io/marshmap/reference/make_water_polys.md)
  : Make synthetic water polygons from a thresholded image
- [`make_water_plots()`](https://umass-uas-salt-marsh.github.io/marshmap/reference/make_water_plots.md)
  : Make synthetic water plots and merge them into field transects
- [`screen()`](https://umass-uas-salt-marsh.github.io/marshmap/reference/screen.md)
  : Visually screen orthoimages via a web app
- [`derive()`](https://umass-uas-salt-marsh.github.io/marshmap/reference/derive.md)
  : Create derived variables
- [`sample()`](https://umass-uas-salt-marsh.github.io/marshmap/reference/sample.md)
  : Sample orthoimages for field-collected data
- [`unet_prep()`](https://umass-uas-salt-marsh.github.io/marshmap/reference/unet_prep.md)
  : Pre-process data for U-Net
- [`create_py_env()`](https://umass-uas-salt-marsh.github.io/marshmap/reference/create_py_env.md)
  : Create Python 3.10 env for U-Net
- [`train()`](https://umass-uas-salt-marsh.github.io/marshmap/reference/train.md)
  : Train and assess U-Net model
- [`fit()`](https://umass-uas-salt-marsh.github.io/marshmap/reference/fit.md)
  : Build statistical models of vegetation cover
- [`map()`](https://umass-uas-salt-marsh.github.io/marshmap/reference/map.md)
  : Produce geoTIFF maps of predicted vegetation cover from fitted
  models
- [`pretty_map()`](https://umass-uas-salt-marsh.github.io/marshmap/reference/pretty_map.md)
  : Make a nice PNG map from a map result
- [`map_rules()`](https://umass-uas-salt-marsh.github.io/marshmap/reference/map_rules.md)
  : Override a map with rule-based classes
- [`unet_prep_map()`](https://umass-uas-salt-marsh.github.io/marshmap/reference/unet_prep_map.md)
  : Prepare map patches for U-Net prediction
- [`mosaic()`](https://umass-uas-salt-marsh.github.io/marshmap/reference/mosaic.md)
  : Combines multiple maps, filling in missing data

## Reporting and management functions

These functions report data and model status.

- [`fitinfo()`](https://umass-uas-salt-marsh.github.io/marshmap/reference/fitinfo.md)
  : Display information on model fits
- [`fitset()`](https://umass-uas-salt-marsh.github.io/marshmap/reference/fitset.md)
  : Set model scores and comments
- [`fitpurge()`](https://umass-uas-salt-marsh.github.io/marshmap/reference/fitpurge.md)
  : Purge selected fits from fits database
- [`mapinfo()`](https://umass-uas-salt-marsh.github.io/marshmap/reference/mapinfo.md)
  : Display information on maps
- [`mappurge()`](https://umass-uas-salt-marsh.github.io/marshmap/reference/mappurge.md)
  : Purge selected maps from maps database
- [`assess()`](https://umass-uas-salt-marsh.github.io/marshmap/reference/assess.md)
  : Assess a model fit from validation data
- [`unet_importance()`](https://umass-uas-salt-marsh.github.io/marshmap/reference/unet_importance.md)
  : Permutation importance for a U-Net fit
- [`flights_report()`](https://umass-uas-salt-marsh.github.io/marshmap/reference/flights_report.md)
  : Produce reports on orthoimages for all sites
- [`sample_freq()`](https://umass-uas-salt-marsh.github.io/marshmap/reference/sample_freq.md)
  : Create a frequency table of number of cells by subclass from field
  data
- [`importance()`](https://umass-uas-salt-marsh.github.io/marshmap/reference/importance.md)
  : Produce a summary of variable importance across multiple fits
- [`flightinfo()`](https://umass-uas-salt-marsh.github.io/marshmap/reference/flightinfo.md)
  : Summarize orthos at a single site
- [`fieldinfo()`](https://umass-uas-salt-marsh.github.io/marshmap/reference/fieldinfo.md)
  : Summarize number of field-sampled polys and pixels by class and year
- [`fieldsites()`](https://umass-uas-salt-marsh.github.io/marshmap/reference/fieldsites.md)
  : Count field polys by subclass and site
- [`sampleinfo()`](https://umass-uas-salt-marsh.github.io/marshmap/reference/sampleinfo.md)
  : Give summary of sample data file
- [`compare()`](https://umass-uas-salt-marsh.github.io/marshmap/reference/compare.md)
  : Compare U-Net training runs

## Utility functions

Uncommonly-used utility functions.

- [`init()`](https://umass-uas-salt-marsh.github.io/marshmap/reference/init.md)
  : Initialize marshmap with user parameters
- [`build_flights_db()`](https://umass-uas-salt-marsh.github.io/marshmap/reference/build_flights_db.md)
  : Build or update the flights database
- [`find_orthos()`](https://umass-uas-salt-marsh.github.io/marshmap/reference/find_orthos.md)
  : Find orthophotos for a site
- [`maketiles()`](https://umass-uas-salt-marsh.github.io/marshmap/reference/maketiles.md)
  : Create tiles with numbered blocks
- [`refit()`](https://umass-uas-salt-marsh.github.io/marshmap/reference/refit.md)
  : Relaunches specified fits, purging the old job and fit
- [`upscale_clone()`](https://umass-uas-salt-marsh.github.io/marshmap/reference/upscale_clone.md)
  : Clones a site directory at a new grain
- [`upscale_more()`](https://umass-uas-salt-marsh.github.io/marshmap/reference/upscale_more.md)
  : Adds more metrics to an already existing upscaled clone

## slurmcollie functions

These functions are part of the
[slurmcollie](https://github.com/UMassCDS/slurmcollie) package, used to
manage batch jobs on the Unity cluster.

- [`info()`](https://rdrr.io/pkg/slurmcollie/man/info.html) : Give info
  on batch jobs (from slurmcollie)
- [`showlog()`](https://rdrr.io/pkg/slurmcollie/man/showlog.html) :
  Prints the contents log file for a batch job (from slurmcollie)
- [`kill()`](https://rdrr.io/pkg/slurmcollie/man/kill.html) : Kill
  launched Slurm jobs (from slurmcollie)
- [`purge()`](https://rdrr.io/pkg/slurmcollie/man/purge.html) : Purge
  selected jobs from the jobs database (from slurmcollie)
