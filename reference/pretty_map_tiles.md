# Get basemap tiles for pretty_map

Get basemap tiles for pretty_map

## Usage

``` r
pretty_map_tiles(x, provider, res = NULL, zoom = NULL)
```

## Arguments

- x:

  sf polygon of the area, in the map's CRS

- provider:

  Tile provider

- res:

  Target resolution (map units per pixel), used to choose the zoom

- zoom:

  Zoom level; overrides `res`

## Value

RGB SpatRaster in the map's CRS, or NULL on failure
