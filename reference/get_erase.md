# Get erase polygons for a map

Finds and reads the polygons used to erase bad areas (e.g., beaches and
surf) from maps. By default these are `erase.gpkg` (or `erase.shp`) in
the site's shapefiles directory.

## Usage

``` r
get_erase(erase, site, crs)
```

## Arguments

- erase:

  TRUE to use the site's erase file if there is one, FALSE for no
  erasing, or the path to a shapefile or GeoPackage

- site:

  Three-letter site code

- crs:

  CRS to project the polygons to (e.g., the map's), or NULL to leave
  them as is

## Value

SpatVector of erase polygons, or NULL if not erasing
