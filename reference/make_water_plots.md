# Make synthetic water plots and merge them into field transects

Second step in replacing field water samples with synthetic ones (see
[`make_water_polys()`](https://umass-uas-salt-marsh.github.io/marshmap/reference/make_water_polys.md)).
Scatters circular plots in the water polys in `<SITE>_water_polys.gpkg`,
and merges them into `<SITE>_transects.gpkg`, replacing any synthetic
water plots from a previous run.

## Usage

``` r
make_water_plots(
  site,
  resources = NULL,
  local = FALSE,
  trap = TRUE,
  comment = NULL
)
```

## Arguments

- site:

  One or more site names, using 3 letter abbreviation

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

- Field polys with subclasses in `drop` are dropped from the transects
  (e.g., `20:27` to drop all field water).

- For each water subclass in the water polys, up to `nplots` plots are
  placed using a grid of `cell` m cells laid over the water. Cells that
  contain any water are visited in random order, and a random point in
  the water in each cell becomes a candidate plot center. This spreads
  plots in proportion to the landscape area with water rather than the
  amount of water, so small ditches and pools aren't swamped by big
  creeks, pools, and open water.

- Candidates closer than `spacing` m to an existing plot are skipped, as
  are candidates whose plots overlap any remaining field poly; the
  numbers skipped are reported.

- Plots are circles of radius `plot_radius`, clipped to the water poly,
  so plots at the water's edge won't be round.

- Plots get `source = 'water plots'` (field polys get
  `source = 'field'`), `year` from the `year` parameter or, if that's
  null, the year of the source flight, new unique `poly` ids, and
  `bypoly` folds. Existing field polys keep their `poly` ids and folds.

Placement uses `seed`, so results are repeatable. Parameters are in the
`make_water` block in `pars.yml`, nested by site; see
[`water_pars()`](https://umass-uas-salt-marsh.github.io/marshmap/reference/water_pars.md).
Parameters used here are `plot_radius`, `nplots`, `spacing`, `cell`,
`drop`, `year`, and `seed` (plus `source` if `year` is null).

This runs after `gather`, which writes the transects.
`gather(make_water = TRUE)` runs both steps.
