# Fill holes in polygons smaller than a minimum area

Fill holes in polygons smaller than a minimum area

## Usage

``` r
fill_holes(g, min_area)
```

## Arguments

- g:

  `sfc` of POLYGONs

- min_area:

  Holes smaller than this (in m^2) are filled; 0 or NULL to fill none

## Value

`sfc` with small holes removed
