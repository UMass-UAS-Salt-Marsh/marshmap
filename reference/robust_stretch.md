# Linear stretch that isn't blown out by small, very bright areas

A standard 2-98% stretch fails when bright features (beaches, sun glint,
breaking waves) cover more than ~2% of the image: the upper limit lands
on the beach and the vegetation ends up crammed into the bottom of the
range. Here the upper limit is capped at `k` times the
median-to-90th-percentile spread above the median, so it tracks the bulk
of the scene. Bright features saturate to white. For images without such
features, the cap is usually above the 98th percentile and the result is
the usual 2-98% stretch. Zeros are treated as nodata.

## Usage

``` r
robust_stretch(x, k = 1.5, n = 2e+05)
```

## Arguments

- x:

  SpatRaster with 3 bands (in R, G, B order)

- k:

  Multiplier on the median-to-90th-percentile spread for the upper limit

- n:

  Sample size for estimating quantiles

## Value

SpatRaster scaled to 0-255
