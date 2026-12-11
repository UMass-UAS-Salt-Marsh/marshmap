# Names for the channels of a U-Net input stack

Channels are stacked in the order of `orthos`, with all bands of each
ortho together (see
[`unet_build_input_stack()`](https://umass-uas-salt-marsh.github.io/marshmap/reference/unet_build_input_stack.md)).
Each channel is named `<ortho>:<band>`, e.g.,
`17Jun22_ESS_Mid_Mica_Ortho.tif:3`. These names are saved with prepped
data and fitted models so a model trained on a subset of orthos
(`use_orthos`) gets the right channels at prediction time.

## Usage

``` r
unet_channel_names(orthos, bands)
```

## Arguments

- orthos:

  Vector of ortho file names, in stack order

- bands:

  Number of bands for each ortho

## Value

Character vector of channel names
