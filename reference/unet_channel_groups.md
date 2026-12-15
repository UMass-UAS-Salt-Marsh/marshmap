# Build channel groups for permutation importance

Build channel groups for permutation importance

## Usage

``` r
unet_channel_groups(channels, groups = NULL)
```

## Arguments

- channels:

  Model channel names (`<file>:<band>`), in model order

- groups:

  Optional named list of custom groups (see
  [`unet_perm_importance()`](https://umass-uas-salt-marsh.github.io/marshmap/reference/unet_perm_importance.md))

## Value

Data frame with `group`, `group_type`, `channels` (compact description),
and list column `idx` (1-based channel indices)
