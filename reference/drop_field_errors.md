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

Shapes are matched on raw point fids: the report's `fids_in_shape`
against the field data's `SourceFIDs` (both comma-separated lists of the
fids of the raw GPS points that make up each shape). A shape is dropped
if any of its source fids are in an error. As a sanity check, matched
shapes should have the same `layer` as the error; mismatches are
reported but the shape is still dropped. Errors that match no shape are
reported.

If the field data don't have `SourceFIDs` (older transects files),
shapes are matched on `layer` and `shape_number` (`polygonnum` in the
field data) instead.

Requires `field_style = transects`.
