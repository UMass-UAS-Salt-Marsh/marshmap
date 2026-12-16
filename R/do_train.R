#' Train and assess U-Net model
#' 
#' Train a U-Net model. Result files are placed in `<site>/unet/<model>`.
#' 
#' @param model The base name of a `.yml` file in `<pars>/unet/` with model parameters. This
#'    file contains parameters used in data prep as well as training. Note that `unet_prep` 
#'    must be run after changing any of these parameters. The `model` file may contain the 
#'    following. Defaults are applied for omitted parameters (see unet_config_defaults.R).
#'    - site: the three-letter site code
#'    - years: the year(s) of field data to fit, or `all` to use all years
#'    - orthos: file names of all orthophotos to include
#'    - patch: size in pixels
#'    - depth: number of of downsampling stages
#'    - classes: vector of target classes (in original classification)
#'    - holdout_col: holdout set to use (uses bypoly<holdout>). Holdout sets are created by
#'      `gather`, numbering each poly from 1 to 10, repeating if necessary. There are 5 sets to 
#'      choose from.
#'    - cv: number of cross-validations. Use 1 for a single model, up to 5 for five-fold 
#'      cross-validation. Cross-validations are systematic, not random. Since there are only 10 
#'      sets in each bypoly, the number of cross-validations is limited by the values of val 
#'      and test. 
#'    - val: validation polys from `holdout_col`. Use NULL to skip validation, or a vector of 
#'      the validation polys for the first cross-validation (these will be incremented for
#'      subsequent validations). For 20% validation holdout, use `val = c(1, 6)`. This will use
#'      `bypoly01 %in% c(1,6)` for the first cross-validation, `c(2, 7)` for the second, and so 
#'      on. 
#'    - test: test polys from `holdout_col`, as with `val`.
#'    - overlap: Proportion overlap of patches
#'    - upscale: number of cells to upscale (default = 1). Use 3 to upscale to 3x3, 5 for 5x5, etc.
#'    - smooth: number of cells to include in moving window mean (default = 1). Use 3 to smooth to 3x3, etc.
#' @param train The base name of a `.yml` file in `<pars>/unet/` with training parameters. 
#'    If present, this overrides parameters in `model`. This file contains parameters used only
#'    in the training phase. The following must be present either in the `model` or `train` file:
#'    - in_channels Number of input channels (8 for multispectral + NDVI + NDRE + DEM)
#'    - n_epochs Number of training epochs
#'    - encoder_name. Pre-trained encoder to use. Choices include `resnet10`, `resnet18`, 
#'     `resnet34`, `resnet50`, `efficientnet-b0`, and others. The lower `resnet` 
#'     numbers have fewer parameters, so may be likely to result in more stable training.
#'    - encoder_weights. `imagenet` start with weights learned on ImageNet (natural images); 
#'      gives faster convergence, but might bias toward RGB patterns. NULL starts with random 
#'      initialization, thus learns everything from this dataset; no bias, but slower training. 
#'    - learning_rate Learning rate for optimizer
#'    - weight_decay. L2 regularization - penalizes large weights to prevent overfitting. 
#'      Higher values (1e-3) = stronger regularization. Lower values (1e-5) = weaker. 
#'    - class_weighting. One of `none`, `freq`, or `sqrt`. If `none`, all classes will be given the 
#'      same weight; `freq` weights them by inverse frequency, and `sqrt` weights by the square
#'      root of the inverse frequency.
#'    - batch_size. How many patches to process together. Larger (16, 32) uses parallelization
#'      on GPUs so trains faster, more stable gradients, uses more GPU memory. Smaller (4, 8) gives
#'      noisier gradients (good regularization), less memory, better for small datasets. Use 8; if
#'      overfitting is a problem, try 4.
#'    - gradient_clip_max_norm. Prevents exploding gradients by capping gradient magnitude. 
#'      Range: 0.5 (aggressive clipping) to 5.0 (gentle); start with 1.0.
#'    - lr_schedule. `none` (default) for a constant learning rate, or `cosine` to decay the
#'      learning rate from `learning_rate` to `lr_min` over `n_epochs`, so the weights settle at
#'      the end of training instead of bouncing from epoch to epoch.
#'    - lr_min. Final learning rate for `lr_schedule: cosine` (default 0).
#'    - checkpoint. `final` (default) uses the model from the last epoch. `best_val` uses the epoch
#'      with the best validation score, so training can run long without the final model
#'      overfitting. Requires a validation set (`val` in the model `.yml`, then `unet_prep`).
#'      The last epoch is kept as `unet_<SITE>_last.pth`, and the chosen epochs are listed in
#'      the summary.
#'    - best_metric. Validation score for `checkpoint: best_val`: `loss` (default; lowest
#'      validation loss, which is smoother) or `ccr` (highest validation CCR).
#'    - use_ordinal If TRUE, use ordinal regression U-Net      
#'    - use_orthos Optional subset of the model's `orthos` to train on. Each entry is an ortho
#'      name (all of its bands) or `<ortho>:<band>` for a single band, e.g.,
#'      `17Jun22_ESS_Mid_Mica_Ortho:4`; names may omit `.tif`. This lets you prep once with a
#'      full set of variables and train on reduced sets. Requires
#'      data prepped since `use_orthos` was added (prep records channel names). The selected
#'      channels are saved with the fit, and mapping uses the same ones. Note that prep drops
#'      pixels with missing data in any ortho, so pixels missing only in excluded orthos are
#'      still left out of training.
#'    - use_classes Optional subset of the model's `classes` to train on (default: all of
#'      `classes`). Pixels in excluded classes are treated as unlabeled: they're left out of
#'      training and test assessment, and the model can't predict them. Requires data prepped
#'      since `use_classes` was added. Don't set `classes` in the train file--labels are prepped
#'      for the model's `classes`, so that's an error; use `use_classes` instead.
#' @param resources Slurm launch resources. See \link[slurmcollie]{launch}. These take priority
#'    over the function's defaults.
#' @param result Name of the fit subdirectory within `<model>/` where this training run's results
#'    are stored (default `"fit"`). Use different names (e.g. `"fit01"`, `"fit02"`) to store
#'    multiple training runs on the same source patches.
#' @param importance If TRUE, compute permutation importance after training (see
#'    [unet_importance()]): how much test CCR, Kappa, and per-class F1 drop when each group of
#'    channels is scrambled. Written to `permutation_importance.csv` in the fit directory and
#'    printed by [assess()]. Adds a few minutes of GPU time. Default FALSE.
#' @param requirecuda If TRUE (default), abort immediately if CUDA is not available rather than
#'    silently falling back to CPU. Set to FALSE only for testing without a GPU.
#' @param local If TRUE, run locally; otherwise, spawn a batch run on Unity
#' @param trap If TRUE, trap errors in local mode; if FALSE, use normal R error handling. Use this
#'    for debugging. If you get unrecovered errors, the job won't be added to the jobs database. Has
#'    no effect if local = FALSE.
#' @param comment Optional slurmcollie comment
#' @returns Invisibly: list with `confusion_matrix` (combined caret CM across all CVs) and
#'   `cv_ccr` (numeric vector of per-CV test CCR).
#' @import reticulate
#' @export


do_train <- function(model, train, result = 'fit', fitid = NULL, importance = FALSE, requirecuda = TRUE) {

   
   cuda_check(requirecuda)                                                          # make sure CUDA is available
   

   config <- read_yaml(file.path(the$parsdir, 'unet', paste0(model, '.yml')))       # read parameters from model
   config$site <- tolower(config$site)                   # we want to use lowercase for site names
   
   if(!is.null(train)) {                                                            # and train, which takes priority
      tconfig <- read_yaml(file.path(the$parsdir, 'unet', paste0(train, '.yml')))
      if(!is.null(tconfig$classes) && !identical(as.integer(unlist(tconfig$classes)), as.integer(unlist(config$classes))))
         stop('Don\'t set classes in the train file (', train, '.yml); prepped labels follow the model\'s classes. Use use_classes to train on a subset.')
      config <- modifyList(config, tconfig)
      message('Training file is ', paste0(train, '.yml'))
   }

   
   # Source the Python training script
   message('Sourcing Python code & initializing...')
   source_python("inst/python/train_unet.py")

   model_dir      <- file.path(resolve_dir(the$unetdir, config$site), model)
   patches_dir    <- file.path(model_dir, 'patches')                                # training data (from unet_prep)
   channel_names  <- unet_use_orthos(config, patches_dir)                           # channels to train on, if use_orthos (NULL = all)
   uc             <- unet_use_classes(config, patches_dir)                          # classes to train on, if use_classes
   config$prep_classes <- config$classes                                            # classes in prepped data
   config$classes <- uc$classes                                                     # from here on, classes are the ones we train on
   fit_dir        <- file.path(model_dir, result)                                   # results for this training run
   all_metrics    <- vector('list', config$cv)                                      # training_metrics.csv per CV
   all_preds      <- list()                                                         # prediction factors across CVs
   all_labels_all <- list()                                                         # label factors across CVs
   cv_ccr         <- numeric(config$cv)                                             # final test CCR per CV

   for(i in seq_len(config$cv)) {                                                   # For each cross-validation iteration,
      data_dir   <- file.path(patches_dir, paste0('set', i))                        # patches from unet_prep
      output_dir <- file.path(fit_dir,     paste0('set', i))                        # set-specific fit results

      message('')
      message('************ Cross-validation iteration ', i, ' of ', config$cv, ' ************')

      train_unet(
         site                  = config$site,
         data_dir              = data_dir,
         output_dir            = output_dir,
         use_ordinal           = config$use_ordinal,
         original_classes      = as.integer(config$classes),
         num_classes           = length(config$classes),
         encoder_name          = config$encoder_name,
         encoder_weights       = config$encoder_weights,
         learning_rate         = config$learning_rate,
         weight_decay          = config$weight_decay,
         class_weighting       = config$class_weighting,
         n_epochs              = as.integer(config$n_epochs),
         batch_size            = as.integer(config$batch_size),
         gradient_clip_max_norm = config$gradient_clip_max_norm,
         lr_schedule           = if(is.null(config$lr_schedule)) 'none' else config$lr_schedule,
         lr_min                = if(is.null(config$lr_min)) 0 else as.numeric(config$lr_min),
         checkpoint            = if(is.null(config$checkpoint)) 'final' else config$checkpoint,
         best_metric           = if(is.null(config$best_metric)) 'loss' else config$best_metric,
         test_interval         = as.integer(if (!is.null(config$test_interval)) config$test_interval else 1L),
         requirecuda           = requirecuda,
         channel_names         = if(is.null(channel_names)) NULL else as.list(channel_names),
         label_map             = if(is.null(uc$label_map)) NULL else as.list(uc$label_map)
      )

      # Read metrics CSV for later plotting
      metrics_path     <- file.path(output_dir, 'training_metrics.csv')
      all_metrics[[i]] <- read.csv(metrics_path, na.strings = c('', 'NA'))

      cp_path <- file.path(output_dir, 'checkpoint.json')                          # epoch chosen by best-validation checkpoint
      if(identical(config$checkpoint, 'best_val') && file.exists(cp_path))
         config$best_epochs[i] <- jsonlite::read_json(cp_path)$best_epoch

      # Predict on test set
      message('Predicting on test set for CV ', i, '...')
      model_file   <- file.path(output_dir, paste0('unet_', toupper(config$site), '_final.pth'))
      pred_results <- unet_predict(model_file, data_dir, config$site, dataset = 'test')

      cv_ccr[i]           <- mean(pred_results$predictions == pred_results$labels)
      all_preds[[i]]      <- pred_results$predictions
      all_labels_all[[i]] <- pred_results$labels

      message(sprintf('   CV %d test CCR: %.2f%%', i, cv_ccr[i] * 100))
   }


   # ── Final summary ──────────────────────────────────────────────────────────────
   message('\n', strrep('=', 60))
   message('Final test CCR per cross-validation:')
   for(i in seq_len(config$cv))
      message(sprintf('  CV %d: %.2f%%', i, cv_ccr[i] * 100))
   message(sprintf('  Mean: %.2f%%', mean(cv_ccr) * 100))

   # Combined confusion matrix (sum across all CVs)
   combined_preds  <- do.call(c, all_preds)
   combined_labels <- do.call(c, all_labels_all)
   cm <- unet_confusion_matrix(list(predictions = combined_preds, labels = combined_labels))
   print(cm)

   # Save confusion matrix
   cm_path <- file.path(fit_dir, 'confusion_matrix.rds')
   saveRDS(cm, cm_path)
   message('Confusion matrix saved to: ', cm_path)

   write_train_summary(model, train, fit_dir, config, cm, cv_ccr, fitid = fitid)


   # ── Plots ─────────────────────────────────────────────────────────────────────
   if (isTRUE(config$plot_curves)) {
      unet_training_plot(all_metrics, config, fit_dir, config$site)
   }


   # ── Permutation importance (optional) ─────────────────────────────────────────
   if (isTRUE(importance))
      unet_perm_importance(fit_dir)


   # ── Write temp results file for train_finish ──────────────────────────────────
   if (!is.null(fitid)) {
      hyper <- paste(
         sprintf('encoder=%s',  config$encoder_name),
         sprintf('weights=%s',  if(!is.null(config$encoder_weights)) config$encoder_weights else 'NULL'),
         sprintf('lr=%s',       config$learning_rate),
         sprintf('wd=%s',       config$weight_decay),
         sprintf('batch=%d',    as.integer(config$batch_size)),
         sprintf('epochs=%d',   as.integer(config$n_epochs)),
         sprintf('weighting=%s', config$class_weighting),
         sprintf('clip=%s',     config$gradient_clip_max_norm),
         sep = ', '
      )
      saveRDS(list(
         CCR     = as.numeric(cm$overall['Accuracy']),
         kappa   = as.numeric(cm$overall['Kappa']),
         vars    = as.integer(length(if(is.null(config$use_orthos)) config$orthos else config$use_orthos)),
         holdout = length(do.call(c, all_labels_all)),
         hyper   = hyper,
         fit_dir = fit_dir
      ), file.path(the$modelsdir, paste0('zz_', fitid, '_train.RDS')))
   }


   invisible(list(confusion_matrix = cm, cv_ccr = cv_ccr))
}