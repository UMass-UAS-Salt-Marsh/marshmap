# Train and assess U-Net model

Train a U-Net model. Result files are placed in `<site>/unet/<model>`.

## Usage

``` r
train(
  model,
  train = "train",
  result = NULL,
  importance = FALSE,
  requirecuda = TRUE,
  resources = NULL,
  local = FALSE,
  trap = TRUE,
  comment = NULL
)
```

## Arguments

- model:

  The base name of a `.yml` file in `<pars>/unet/` with model
  parameters. This file contains parameters used in data prep as well as
  training. Note that `unet_prep` must be run after changing any of
  these parameters. The `model` file may contain the following. Defaults
  are applied for omitted parameters (see unet_config_defaults.R).

  - site: the three-letter site code

  - years: the year(s) of field data to fit, or `all` to use all years

  - orthos: file names of all orthophotos to include

  - patch: size in pixels

  - depth: number of of downsampling stages

  - classes: vector of target classes (in original classification)

  - holdout_col: holdout set to use (uses bypoly). Holdout sets are
    created by `gather`, numbering each poly from 1 to 10, repeating if
    necessary. There are 5 sets to choose from.

  - cv: number of cross-validations. Use 1 for a single model, up to 5
    for five-fold cross-validation. Cross-validations are systematic,
    not random. Since there are only 10 sets in each bypoly, the number
    of cross-validations is limited by the values of val and test.

  - val: validation polys from `holdout_col`. Use NULL to skip
    validation, or a vector of the validation polys for the first
    cross-validation (these will be incremented for subsequent
    validations). For 20% validation holdout, use `val = c(1, 6)`. This
    will use `bypoly01 %in% c(1,6)` for the first cross-validation,
    `c(2, 7)` for the second, and so on.

  - test: test polys from `holdout_col`, as with `val`.

  - overlap: Proportion overlap of patches

  - upscale: number of cells to upscale (default = 1). Use 3 to upscale
    to 3x3, 5 for 5x5, etc.

  - smooth: number of cells to include in moving window mean (default =
    1). Use 3 to smooth to 3x3, etc.

- train:

  The base name of a `.yml` file in `<pars>/unet/` with training
  parameters. If present, this overrides parameters in `model`. This
  file contains parameters used only in the training phase. The
  following must be present either in the `model` or `train` file:

  - in_channels Number of input channels (8 for multispectral + NDVI +
    NDRE + DEM)

  - n_epochs Number of training epochs

  - encoder_name. Pre-trained encoder to use. Choices include
    `resnet10`, `resnet18`, `resnet34`, `resnet50`, `efficientnet-b0`,
    and others. The lower `resnet` numbers have fewer parameters, so may
    be likely to result in more stable training.

  - encoder_weights. `imagenet` start with weights learned on ImageNet
    (natural images); gives faster convergence, but might bias toward
    RGB patterns. NULL starts with random initialization, thus learns
    everything from this dataset; no bias, but slower training.

  - learning_rate Learning rate for optimizer

  - weight_decay. L2 regularization - penalizes large weights to prevent
    overfitting. Higher values (1e-3) = stronger regularization. Lower
    values (1e-5) = weaker.

  - class_weighting. One of `none`, `freq`, or `sqrt`. If `none`, all
    classes will be given the same weight; `freq` weights them by
    inverse frequency, and `sqrt` weights by the square root of the
    inverse frequency.

  - batch_size. How many patches to process together. Larger (16, 32)
    uses parallelization on GPUs so trains faster, more stable
    gradients, uses more GPU memory. Smaller (4, 8) gives noisier
    gradients (good regularization), less memory, better for small
    datasets. Use 8; if overfitting is a problem, try 4.

  - gradient_clip_max_norm. Prevents exploding gradients by capping
    gradient magnitude. Range: 0.5 (aggressive clipping) to 5.0
    (gentle); start with 1.0.

  - lr_schedule. `none` (default) for a constant learning rate, or
    `cosine` to decay the learning rate from `learning_rate` to `lr_min`
    over `n_epochs`, so the weights settle at the end of training
    instead of bouncing from epoch to epoch.

  - lr_min. Final learning rate for `lr_schedule: cosine` (default 0).

  - checkpoint. `final` (default) uses the model from the last epoch.
    `best_val` uses the epoch with the best validation score, so
    training can run long without the final model overfitting. Requires
    a validation set (`val` in the model `.yml`, then `unet_prep`). The
    last epoch is kept as `unet_<SITE>_last.pth`, and the chosen epochs
    are listed in the summary.

  - best_metric. Validation score for `checkpoint: best_val`: `loss`
    (default; lowest validation loss, which is smoother) or `ccr`
    (highest validation CCR).

  - use_ordinal If TRUE, use ordinal regression U-Net

  - use_orthos Optional subset of the model's `orthos` to train on. Each
    entry is an ortho name (all of its bands) or `<ortho>:<band>` for a
    single band, e.g., `17Jun22_ESS_Mid_Mica_Ortho:4`; names may omit
    `.tif`. This lets you prep once with a full set of variables and
    train on reduced sets. Requires data prepped since `use_orthos` was
    added (prep records channel names). The selected channels are saved
    with the fit, and mapping uses the same ones. Note that prep drops
    pixels with missing data in any ortho, so pixels missing only in
    excluded orthos are still left out of training.

  - use_classes Optional subset of the model's `classes` to train on
    (default: all of `classes`). Pixels in excluded classes are treated
    as unlabeled: they're left out of training and test assessment, and
    the model can't predict them. Requires data prepped since
    `use_classes` was added. Don't set `classes` in the train
    file–labels are prepped for the model's `classes`, so that's an
    error; use `use_classes` instead.

- result:

  Name for this training run's result subdirectory. If NULL (default),
  automatically increments to the next available `fitNN` name (e.g.
  `"fit01"`, `"fit02"`), skipping names used by existing directories or
  by other fits of this model in the fits database (including runs still
  waiting in the queue), and creates the directory at launch to reserve
  it. Specify explicitly to overwrite an existing run.

- importance:

  If TRUE, compute permutation importance after training (see
  [`unet_importance()`](https://umass-uas-salt-marsh.github.io/marshmap/reference/unet_importance.md)):
  how much test CCR, Kappa, and per-class F1 drop when each group of
  channels is scrambled. Written to `permutation_importance.csv` in the
  fit directory and printed by
  [`assess()`](https://umass-uas-salt-marsh.github.io/marshmap/reference/assess.md).
  Adds a few minutes of GPU time. Default FALSE.

- requirecuda:

  If TRUE (default), abort immediately if CUDA is not available rather
  than silently falling back to CPU. Set to FALSE only for testing
  without a GPU.

- resources:

  Slurm launch resources. See
  [launch](https://rdrr.io/pkg/slurmcollie/man/launch.html). These take
  priority over the function's defaults. **Note that this function
  requires GPUs**. By default, it requests 1 L40S (preferred), but will
  accept V100 or RTX 2080 Ti. To specify only L40S, use
  `resources = list(constraint = 'l40s')`.

- local:

  If TRUE, run locally; otherwise, spawn a batch run on Unity

- trap:

  If TRUE, trap errors in local mode; if FALSE, use normal R error
  handling. Use this for debugging. If you get unrecovered errors, the
  job won't be added to the jobs database. Has no effect if local =
  FALSE.

- comment:

  Optional slurmcollie comment
