# Assemble U-Net map predictions into a georeferenced GeoTIFF

Reads the predicted classes written by `predict_unet_map.py`
(overlapping patches already averaged, nodata masked), maps them back to
original class numbers, and writes a GeoTIFF with a color table matching
the project classes. Works a strip at a time, so memory use is small.

## Usage

``` r
unet_assemble_map(
  patches_dir,
  output_file,
  config,
  write_probs = FALSE,
  erase = NULL
)
```

## Arguments

- patches_dir:

  Directory with map metadata and prediction outputs

- output_file:

  Full path for the output GeoTIFF

- config:

  Config list (from prep yaml, with `classes` and `site`)

- write_probs:

  If TRUE, also write per-class probability layers as a multi-band
  GeoTIFF alongside the classification

- erase:

  SpatVector of polygons to erase (set to nodata), or NULL. Probability
  layers aren't erased.
