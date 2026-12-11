# Make a circular plot clipped to a water poly

Keeps only the piece of the clipped circle that contains the center.

## Usage

``` r
clip_plot(pt, poly, radius)
```

## Arguments

- pt:

  `sfc` with one point (plot center)

- poly:

  `sfc` with one water poly containing `pt`

- radius:

  Plot radius (m)

## Value

`sfc` with one POLYGON, or NULL if clipping fails
