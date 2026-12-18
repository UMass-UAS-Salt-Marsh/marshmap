# Make a pretty map at the end of a map run, if requested

Errors (e.g., no internet for basemap tiles on a compute node) become
warnings, so they don't fail the map run. You can always run
[`pretty_map()`](https://umass-uas-salt-marsh.github.io/marshmap/reference/pretty_map.md)
afterwards.

## Usage

``` r
run_pretty_map(opt, tif, site, erase = TRUE)
```

## Arguments

- opt:

  FALSE, TRUE, or a list of arguments to
  [`pretty_map()`](https://umass-uas-salt-marsh.github.io/marshmap/reference/pretty_map.md)

- tif:

  Path to the map geoTIFF

- site:

  Site code

- erase:

  Passed to
  [`pretty_map()`](https://umass-uas-salt-marsh.github.io/marshmap/reference/pretty_map.md),
  unless `opt` includes `erase`
