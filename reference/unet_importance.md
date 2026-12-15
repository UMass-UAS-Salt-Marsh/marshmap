# Permutation importance for a U-Net fit

Reports how much holdout accuracy (CCR, Kappa, and per-class F1) drops
when each group of input channels is scrambled across patches. Uses the
trained model as-is (inference only), with the same holdout patches,
cross-validation sets, normalization, and weights as the normal
assessment. Results are saved to `permutation_importance.csv` in the fit
directory, and
[`assess()`](https://umass-uas-salt-marsh.github.io/marshmap/reference/assess.md)
prints them after the usual summary. See
[`unet_perm_importance()`](https://umass-uas-salt-marsh.github.io/marshmap/reference/unet_perm_importance.md)
for details on the channel groups and output.

## Usage

``` r
unet_importance(
  fitid,
  groups = NULL,
  n_repeats = 3,
  seed = 1,
  dataset = "test",
  requirecuda = TRUE,
  resources = NULL,
  local = FALSE,
  trap = TRUE,
  comment = NULL
)
```

## Arguments

- fitid:

  Id of a U-Net fit in the fits database

- groups:

  Optional named list of custom channel groups, replacing the automatic
  ones (one per file; by layer type; by flight). Each element is a
  vector of file names (all bands; `.tif` optional) and/or channel names
  (`<file>:<band>`). An `ALL` group is always included.

- n_repeats:

  Number of permutations for each group

- seed:

  Random seed

- dataset:

  Holdout set to assess: `test` (as in the normal assessment) or
  `validate`

- requirecuda:

  If TRUE (default), abort if CUDA is not available rather than running
  on CPU

- resources:

  Slurm launch resources. See
  [launch](https://rdrr.io/pkg/slurmcollie/man/launch.html). These take
  priority over the function's defaults.

- local:

  If TRUE, run locally; otherwise, spawn a batch run on Unity

- trap:

  If TRUE, trap errors in local mode; if FALSE, use normal R error
  handling

- comment:

  Optional slurmcollie comment

## Details

You can also get permutation importance at training time with
`train(..., importance = TRUE)`.
