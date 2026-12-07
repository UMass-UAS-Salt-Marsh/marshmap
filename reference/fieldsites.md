# Count field polys by subclass and site

Quick and dirty: a table with subclass in rows, site in columns, and the
number of polys (points, lines, and polygons) across all years in each
cell, with totals. Reads raw shapes, so no buffering is done or needed.

## Usage

``` r
fieldsites(file = "C:/Work/saltmarsh/data/all_EPA_field/shapes_output.gpkg")
```

## Arguments

- file:

  GeoPackage with raw field data for all sites

## Value

A table of poly counts
