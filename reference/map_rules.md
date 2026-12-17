# Override a map with rule-based classes

Applies simple rules to a map from
[`map()`](https://umass-uas-salt-marsh.github.io/marshmap/reference/map.md),
for classes the model can't predict, such as upland (from a DEM) or bare
ground (from NDVI). Each rule is an R expression over the model's
predicted class (`class`) and named layers from the site's flights
directory; where it's TRUE, the pixel gets the rule's class. Rules are
applied in order and the first match wins. Rules only change pixels the
model mapped (they don't fill holes in the map).

## Usage

``` r
map_rules(
  map,
  rules,
  layers,
  site = NULL,
  classes = NULL,
  file = NULL,
  overwrite = FALSE
)
```

## Arguments

- map:

  A map id from the maps database, or the path to a map geoTIFF (see
  [`pretty_map()`](https://umass-uas-salt-marsh.github.io/marshmap/reference/pretty_map.md))

- rules:

  Named character vector of rules. Names are class codes in
  `classes.txt` (in the same column as the map's classes, e.g.,
  `ICS_V5`); values are R expressions using `class` and the names of
  `layers`, e.g.,
  `c('107' = 'dem > 2.75 & class != 101', '106' = 'ndvi < 0.15 & class != 101 & dem > 1.2')`.
  Photogrammetric DEMs are unreliable over water (spikes of several
  meters), so exclude water from elevation rules.

- layers:

  Named character vector of layers used in the rules, e.g.,
  `c(dem = '06Oct21_ESS_Low_Mica_DEM', ndvi = '17Jun22_ESS_Mid_Mica_Ortho__NDVI')`.
  Files are looked for in the site's flights directory (`.tif`
  optional), or give full paths. Layers that don't line up with the map
  are resampled to it (bilinear).

- site:

  Three-letter site code. Usually found from the maps database or file
  name.

- classes:

  Column of `classes.txt` for class names and colors. Default: as in
  [`pretty_map()`](https://umass-uas-salt-marsh.github.io/marshmap/reference/pretty_map.md).

- file:

  Output geoTIFF. Default is `<map>_rules.tif` next to the map.

- overwrite:

  If TRUE, overwrite an existing output file

## Value

Invisibly, a data frame of pixels changed: `rule`, `from` (predicted
class), `to` (rule class), `pixels`, `percent` (of mapped pixels)

## Details

The result is written as a new geoTIFF (by default `<map>_rules.tif`)
with a color table and class table from `classes.txt`, so
[`pretty_map()`](https://umass-uas-salt-marsh.github.io/marshmap/reference/pretty_map.md)
shows the rule classes in its legend. A text file next to it
(`<map>_rules.txt`) records the rules and layers, and how many pixels
each rule changed, by predicted class.

Rule-based classes have no field validation. Model accuracy statistics
(CCR, Kappa, F1) apply only to the model's classes, outside the areas
the rules override.
