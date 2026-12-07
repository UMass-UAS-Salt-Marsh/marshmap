# Stop if a spatial object's horizontal CRS doesn't match a reference

Use wherever vectors meet rasters (or rasters meet each other) outside
of `gather`. Projection mismatches are always fatal: we never warn and
continue, and never reproject here. Reprojection belongs in `gather`. An
unknown CRS counts as a mismatch.

## Usage

``` r
check_crs(x, ref, what = "data", against = "reference")
```

## Arguments

- x:

  An `sf`, `sfc`, `crs`, `SpatRaster`, or `SpatVector` object, or a CRS
  string

- ref:

  Reference object or CRS string, as for `x`

- what:

  Description of `x` for the error message, e.g., a file name

- against:

  Description of `ref` for the error message

## Value

`x`, invisibly
