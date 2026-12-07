# Allowed target projections for marshmap results

Results are in EPSG:26986 (NAD83 / Massachusetts Mainland, legacy EPA
data) or EPSG:6491 (NAD83(2011) / Massachusetts Mainland; compound
EPSG:6491+5703 is fine). Stops on anything else.

## Usage

``` r
check_target_crs(target)
```

## Arguments

- target:

  Target CRS string

## Value

`target`, invisibly
