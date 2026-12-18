# Read a map raster at output resolution for pretty_map

Each output pixel gets the value of the nearest cell of the
full-resolution raster. Reads row by row from the native data (not
overviews), so memory use is small even for huge maps.

## Usage

``` r
pretty_map_read(r, xlim, ylim, ncol, nrow)
```

## Arguments

- r:

  Map raster

- xlim, ylim:

  Output extent, map units

- ncol, nrow:

  Output size, pixels

## Value

Numeric matrix of class values, `nrow` x `ncol`, NA outside the map
