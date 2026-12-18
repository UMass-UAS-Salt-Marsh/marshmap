# Make a nice PNG map from a map result

Takes a geoTIFF from
[`map()`](https://umass-uas-salt-marsh.github.io/marshmap/reference/map.md)
and makes a PNG suitable for reports or static web pages: the predicted
classes over a simple basemap, with the site footprint, a legend, a
north arrow, a scale bar in meters, and an inset showing the site on the
coast of Massachusetts. You can also make one when mapping, with
`map(..., pretty_map = TRUE)`.

## Usage

``` r
pretty_map(
  map,
  site = NULL,
  file = NULL,
  size = 6.5,
  dpi = 600,
  classes = NULL,
  legend = "auto",
  inset = "auto",
  scalebar = "auto",
  basemap = "Stadia.StamenTonerLite",
  inset_basemap = "Esri.WorldGrayCanvas",
  inset_extent = c(-71.5, -69.85, 41.2, 42.9),
  erase = TRUE,
  footprint = NULL,
  footprint_color = "#404040",
  footprint_lwd = 4,
  buffer = 0.05,
  title = TRUE,
  subtitle = TRUE,
  pointsize = 9,
  antialias = 3
)
```

## Arguments

- map:

  A map id from the maps database, or the path to a map geoTIFF. A bare
  file name is looked for in the site's maps directory.

- site:

  Three-letter site code. Usually found from the maps database or the
  file name.

- file:

  Output PNG path. Default is the geoTIFF path with `.png`.

- size:

  Width of the map in inches (height follows the site's shape, up to 9
  inches), or `c(width, height)`. Default is page width, 6.5 inches.

- dpi:

  Resolution, pixels per inch. Default 600 is beautiful for printing,
  PDFs, and zooming in; use ~100 for small web images. The classes are
  drawn at the full resolution of the PNG (each PNG pixel is the nearest
  pixel of the map geoTIFF), so higher `dpi` shows more detail.

- classes:

  Column of `classes.txt` to use for class colors and names, e.g.,
  `ICS_V5`. Default: the fit's `reclass`, or the best match (see
  Details).

- legend:

  Legend position: `auto`, or a corner, e.g., `bottom left`

- inset:

  Inset map position: `auto`, a corner, or FALSE for no inset

- scalebar:

  Scale bar and north arrow position: `auto`, a corner, or FALSE for
  neither

- basemap:

  Basemap tile provider (see
  [`maptiles::get_tiles()`](https://rdrr.io/pkg/maptiles/man/get_tiles.html)),
  or NULL for none

- inset_basemap:

  Tile provider for the inset map

- inset_extent:

  Extent of the inset map, `c(lon_min, lon_max, lat_min, lat_max)`. The
  default covers coastal Massachusetts.

- erase:

  Erase bad areas (such as beaches and surf) from the map. TRUE
  (default) erases the polygons in `erase.gpkg` (or `erase.shp`) in the
  site's shapefiles directory, if there is one; FALSE doesn't erase; or
  give the path to a shapefile or GeoPackage. Use this to erase maps
  made before the erase file existed; maps made since then by
  [`map()`](https://umass-uas-salt-marsh.github.io/marshmap/reference/map.md)
  are already erased.

- footprint:

  Path to a footprint shapefile or GeoPackage. Default is
  `<SITE>_footprint.gpkg` (or `.shp`) in the site's shapefiles
  directory. Use FALSE for none.

- footprint_color:

  Color of the footprint outline

- footprint_lwd:

  Width of the footprint outline

- buffer:

  Space around the footprint, as a proportion of its larger dimension

- title:

  Title above the map: TRUE for the site name (`site_name` in
  `sites.txt`), a character string, or FALSE for none

- subtitle:

  Smaller line under the title: TRUE for the model number (e.g., "model
  1701") when the fit is known, a character string, or FALSE for none

- pointsize:

  Base text size, points

- antialias:

  Smooths class edges: each PNG pixel blends the colors of an
  `antialias` x `antialias` grid of map pixels within it. Use 1 for
  hard-edged pixels (one map pixel per PNG pixel).

## Value

Invisibly, the path to the PNG

## Details

Class colors and names come from `pars/classes.txt` (not the colors
stored in the geoTIFF), so you can change them there. The class column
(e.g., `subclass` or `ICS_V5`) is the one the fit used (`reclass`),
found from the fit's summary in the models directory; if that can't be
found, it's the column in `classes.txt` that best matches the class
names in the geoTIFF. If no column includes all of the map's classes,
the geoTIFF's own colors and names are used.

The basemap is Stadia Maps' Stamen Toner Lite by default. This requires
a Stadia API key, set as `stadia_key: <key>` in `~/marshmap.yml`.
Without a key, Esri World Gray Canvas is used instead. Any provider
known to
[`maptiles::get_tiles()`](https://rdrr.io/pkg/maptiles/man/get_tiles.html)
may be used. Tiles are cached in `<cachedir>/tiles`.

The legend, inset, and scale bar/north arrow are each placed in the
corner that overlaps the site footprint least (legend first, then inset,
then scale bar), unless you say where they go.
