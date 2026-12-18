# Render a map raster at output resolution for pretty_map

Each output pixel is the average color of a `k` x `k` grid of samples
within it, each sample taken from the nearest cell of the
full-resolution raster, with transparency for the share of samples that
are outside the map. This anti-aliases class edges. Reads row by row
from the native data (not overviews), so memory use is small even for
huge maps.

## Usage

``` r
pretty_map_render(r, ct, xlim, ylim, ncol, nrow, k = 3)
```

## Arguments

- r:

  Map raster

- ct:

  Class table, with `value` and `color`

- xlim, ylim:

  Output extent, map units

- ncol, nrow:

  Output size, pixels

- k:

  Samples per pixel in each direction (1 = no anti-aliasing)

## Value

Character matrix of colors, `nrow` x `ncol`
