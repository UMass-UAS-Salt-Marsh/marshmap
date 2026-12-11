# Drop field shapes flagged as errors in the field data errors report

Reads the errors report (`errors_report.csv` in the parameters
directory, or the file named by `errors_report` in the `gather` block of
`pars.yml`) and drops field shapes with `severity = ERROR`. Warnings are
kept.

## Usage

``` r
drop_field_errors(shp, site)
```

## Arguments

- shp:

  `sf` field shapes for one site, from `read_field`

- site:

  Site abbreviation

## Value

`shp` without the error shapes

## Details

The report's `fid` and `fids_in_shape` refer to rows of raw GPS points
before they were assembled into shapes, so they don't match anything in
the transects GeoPackage. Instead, shapes are matched on `layer` and
`shape_number` (`polygonnum` in the field data). As a sanity check, the
report's `point_number` should fall within the shape's `minpointnum` to
`maxpointnum`; mismatches are reported but the shape is still dropped.

Requires `field_style = transects` (the field data must have `layer` and
`polygonnum`).
