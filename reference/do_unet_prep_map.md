# Prepare map patches for U-Net prediction (worker)

Builds the normalized input stack for the full ortho extent (or a
clipped region) and lays out a grid of overlapping patches for GPU
prediction. Reuses
[`unet_build_input_stack()`](https://umass-uas-salt-marsh.github.io/marshmap/reference/unet_build_input_stack.md)
to ensure identical normalization to training.

## Usage

``` r
do_unet_prep_map(model, clip = NULL)
```

## Arguments

- model:

  The model name (base name of the prep `.yml`)

- clip:

  Optional clip extent, vector of `xmin`, `xmax`, `ymin`, `ymax`

## Details

To keep memory low, patches are not cut here. The stack is written once,
a strip at a time, as a raw float32 array (`<SITE>_map_stack.bin`, rows
x cols x channels, C order), along with a uint8 valid mask
(`<SITE>_map_valid.bin`, 1 = valid), a patch-origin CSV, and
`map_metadata.json`. `predict_unet_map.py` memory-maps these and cuts
patches on the fly. Memory use is dominated by building the input stack,
not by the patch overlap.

Output goes to `<site>/unet/<model>/map_patches/` (or
`map_patches_clip_<n>/` when clipped).
