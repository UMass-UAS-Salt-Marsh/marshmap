# Select channels for training from `use_orthos`

`use_orthos` (usually in the train `.yml`) lists a subset of the model's
`orthos` to train on, so data can be prepped once for a full set of
variables and trained on reduced sets. Each entry is either an ortho
name (all of its bands), or `<ortho>:<band>` for a single band, e.g.,
`17Jun22_ESS_Mid_Mica_Ortho:4`. Ortho names may omit `.tif`. Channels
keep their order in the prepped data.

## Usage

``` r
unet_use_orthos(config, patches_dir)
```

## Arguments

- config:

  Model config, with train config merged in

- patches_dir:

  Directory with prepped patches (`set1`, `set2`, ...)

## Value

Character vector of channel names (`<ortho>:<band>`) to train on, or
NULL to use all
