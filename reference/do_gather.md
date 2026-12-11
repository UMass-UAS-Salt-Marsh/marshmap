# Collect raster data for each site

Clip to site boundary, resample and align to standard resolution. This
is an internal function, called by gather.

## Usage

``` r
do_gather(
  site,
  pattern = "",
  update,
  check,
  drone = TRUE,
  field,
  field_rasters = FALSE,
  ignore_bad_classes,
  delete_bad_classes = FALSE,
  drop_errors = FALSE,
  make_water = FALSE,
  replace_ground_truth,
  replace_caches
)
```

## Arguments

- site:

  site, using 3 letter abbreviation

- pattern:

  Regex filtering rasters, case-insensitive. Default = "" (match all).
  Note: only files ending in `.tif` are included in any case. Examples:

  - to match all Mica orthophotos, use `mica_orth`

  - to match all Mica files from July, use `Jun.*mica`

  - to match Mica files for a series of dates, use
    `11nov20.*mica|14oct20.*mica`

- update:

  If TRUE, only process new files, assuming existing files are good;
  otherwise, process all files and replace existing ones.

- check:

  If TRUE, just check to see that source directories and files exist,
  but don't cache or process anything

- drone:

  If TRUE, gather and process drone imagery (geoTIFFs) and run
  `flights_prep`

- field:

  If TRUE, download and process the field transects if they don't
  already exist. The processed transects are saved as
  `<SITE>_transects.gpkg` in the shapefiles directory.

- field_rasters:

  If TRUE, also rasterize field transects (`transects.tif`) and blocks
  shapefiles to match `standard`. Overlaps in the shapefile with more
  than one subclass are erased for the transects raster. Only used for
  random forest models.

- ignore_bad_classes:

  If TRUE, don't throw an error if there are classes in the ground truth
  shapefile that don't occur in `classes.txt`. Only use this if you're
  paying careful attention, because bad classes will crash `do_map` down
  the line.

- delete_bad_classes:

  If TRUE, delete ground truth polys with classes that don't occur in
  `classes.txt`, rather than throwing an error. Deleted classes and poly
  counts are summarized loudly in the log. Use with care: this silently
  shrinks your ground truth for the run, so check the log. Can't be used
  with `ignore_bad_classes`.

- drop_errors:

  If TRUE, drop field shapes flagged as errors in the field data errors
  report. See
  [`gather()`](https://umass-uas-salt-marsh.github.io/marshmap/reference/gather.md).

- make_water:

  If TRUE, replace field water samples with synthetic water plots. See
  [`gather()`](https://umass-uas-salt-marsh.github.io/marshmap/reference/gather.md).

- replace_ground_truth:

  If TRUE, replace ground truth data

- replace_caches:

  If TRUE, all cached images (used for `screen`) are replaced

## Details

***Hanging issues for SFTP***

- SFTP implementations behave differently so I'll have to revise once
  the NAS is up and running.

- Windows dates are a mess for DST. Hopefully Linux won't be.

**When running on Unity**, request 20 GB. It's been using just under 16
GB, and will fail quietly at the default of 8 GB.
