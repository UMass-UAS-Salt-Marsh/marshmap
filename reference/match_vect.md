# Check a vector against a raster, and return it as a SpatVector labeled with the raster's CRS

Stops on any horizontal CRS mismatch (see
[check_crs](https://umass-uas-salt-marsh.github.io/marshmap/reference/check_crs.md)).
When the CRSs match, the vector is given the raster's exact CRS
definition so terra doesn't complain about cosmetic WKT differences.
This relabels; it never transforms coordinates.

## Usage

``` r
match_vect(v, r, what = "vector", against = "raster")
```

## Arguments

- v:

  An `sf` or `SpatVector` object

- r:

  A `SpatRaster`

- what:

  Description of `v` for the error message

- against:

  Description of `r` for the error message

## Value

A `SpatVector`
