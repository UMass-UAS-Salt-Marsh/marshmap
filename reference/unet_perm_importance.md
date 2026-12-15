# Permutation importance for a trained U-Net fit

Measures how much accuracy drops when groups of input channels are
scrambled. For each group, the group's channels are shuffled across
patches (patch i gets the group's channels from patch j, using the same
permutation for every channel in the group). This keeps each channel's
spatial texture and distribution but breaks its link to the labels. The
trained models are used as-is (inference only), on the same holdout
patches, cross-validation sets, normalization and weights as the normal
assessment in
[`do_train()`](https://umass-uas-salt-marsh.github.io/marshmap/reference/do_train.md).
Predictions are pooled across cross-validation sets and scored with
[`unet_confusion_matrix()`](https://umass-uas-salt-marsh.github.io/marshmap/reference/unet_confusion_matrix.md),
as in `do_train`.

## Usage

``` r
unet_perm_importance(
  fit_dir,
  groups = NULL,
  n_repeats = 3,
  seed = 1,
  dataset = "test"
)
```

## Arguments

- fit_dir:

  Fit directory (`<unetdir>/<model>/<result>`)

- groups:

  Optional named list of custom channel groups, replacing the automatic
  ones. Each element is a vector of file names (all bands; `.tif`
  optional) and/or channel names (`<file>:<band>`), e.g.,
  `list(summer = c('17Jun22_ESS_Mid_Mica_Ortho', '17Jun22_ESS_Mid_Mica_Ortho__NDVI'), red_edge = '17Jun22_ESS_Mid_Mica_Ortho.tif:4')`.
  The `all` group is always included.

- n_repeats:

  Number of permutations for each group

- seed:

  Random seed. Each cross-validation set, group, and repeat gets its own
  stream.

- dataset:

  Holdout set to assess: `test` (as in the normal assessment) or
  `validate`

## Value

Invisibly, the importance data frame

## Details

Groups are built automatically from the channel names unless `groups` is
supplied:

- `file`: one group per input file (each multiband ortho, NDVI, NDRE,
  DEM, ...)

- `layer`: all multiband orthos; all of each derived layer type (all
  NDVI, all NDRE, ...); all DEMs

- `flight`: everything from one flight (date and tide stage), e.g., the
  ortho with its NDVI and NDRE; the high-tide flight is one of these

- `all`: every channel (a sanity check: Kappa should drop to about 0)

A group with exactly the same channels as an earlier one is dropped, and
its type is added to the earlier group's `group_type` (e.g.,
`file/layer` for a lone DEM).

Results are written to `permutation_importance.csv` in the fit
directory, with one row for each group and metric (`CCR`, `Kappa`,
`F1_<class>`): `group`, `group_type`, `channels`, `n_repeats`, `metric`,
`baseline`, `permuted_mean`, `drop_mean`, `drop_sd`. Drops are baseline
minus permuted, so positive drops mean the group matters.
[`assess()`](https://umass-uas-salt-marsh.github.io/marshmap/reference/assess.md)
prints a compact version of this table for U-Net fits when the file
exists.
