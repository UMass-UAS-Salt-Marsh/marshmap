# Make synthetic water polygons from a thresholded image

First step in replacing field water samples with synthetic ones.
Thresholds a gathered image (e.g., NIR from a high-tide orthophoto),
drops patches smaller than the minimum mapping unit, fills holes smaller
than `hole_mmu` (e.g., sun glint speckles in pools), trims the result
inward, and writes `<SITE>_water_polys.gpkg` in the site's shapefiles
directory, with every poly assigned the default `subclass`. The second
step,
[`make_water_plots()`](https://umass-uas-salt-marsh.github.io/marshmap/reference/make_water_plots.md),
scatters circular plots in these polys and merges them into the field
transects.

## Usage

``` r
make_water_polys(
  site,
  replace = FALSE,
  resources = NULL,
  local = FALSE,
  trap = TRUE,
  comment = NULL
)
```

## Arguments

- site:

  One or more site names, using 3 letter abbreviation

- replace:

  If TRUE, replace existing water polys even if they've been labeled

- resources:

  Slurm launch resources. See
  [launch](https://rdrr.io/pkg/slurmcollie/man/launch.html). These take
  priority over the function's defaults.

- local:

  If TRUE, run locally; otherwise, spawn a batch run on Unity

- trap:

  If TRUE, trap errors in local mode; if FALSE, use normal R error
  handling. Use this for debugging. Has no effect if local = FALSE.

- comment:

  Optional slurmcollie comment

## Details

To assign water subclasses by photo interpretation, run this, edit
`subclass` in `<SITE>_water_polys.gpkg` in GIS, then run
[`make_water_plots()`](https://umass-uas-salt-marsh.github.io/marshmap/reference/make_water_plots.md).
`gather(make_water = TRUE)` never overwrites labeled polys, so your
labels survive a fresh gather. This function won't overwrite labeled
polys either, unless `replace = TRUE`.

Parameters are in the `make_water` block in `pars.yml`, nested by site;
see
[`water_pars()`](https://umass-uas-salt-marsh.github.io/marshmap/reference/water_pars.md).
Parameters used here are `source`, `band`, `threshold`, `lessthan`,
`mmu`, `hole_mmu`, `trim`, and `subclass`. The source image must already
have been gathered.
