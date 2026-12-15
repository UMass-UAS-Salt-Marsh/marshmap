# Run permutation importance for a U-Net fit (batch worker)

Called by
[`unet_importance()`](https://umass-uas-salt-marsh.github.io/marshmap/reference/unet_importance.md).

## Usage

``` r
do_unet_importance(
  fitid,
  groups = NULL,
  n_repeats = 3,
  seed = 1,
  dataset = "test",
  requirecuda = TRUE
)
```

## Arguments

- fitid:

  Id of a U-Net fit in the fits database

- groups:

  Custom channel groups, or NULL

- n_repeats:

  Number of permutations for each group

- seed:

  Random seed

- dataset:

  Holdout set: `test` or `validate`

- requirecuda:

  If TRUE, abort if CUDA is not available
