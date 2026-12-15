#' Permutation importance for a U-Net fit
#'
#' Reports how much holdout accuracy (CCR, Kappa, and per-class F1) drops when each group of
#' input channels is scrambled across patches. Uses the trained model as-is (inference only),
#' with the same holdout patches, cross-validation sets, normalization, and weights as the
#' normal assessment. Results are saved to `permutation_importance.csv` in the fit directory,
#' and [assess()] prints them after the usual summary. See [unet_perm_importance()] for
#' details on the channel groups and output.
#'
#' You can also get permutation importance at training time with `train(..., importance = TRUE)`.
#'
#' @param fitid Id of a U-Net fit in the fits database
#' @param groups Optional named list of custom channel groups, replacing the automatic ones
#'    (one per file; by layer type; by flight). Each element is a vector of file names (all bands;
#'    `.tif` optional) and/or channel names (`<file>:<band>`). An `ALL` group is always included.
#' @param n_repeats Number of permutations for each group
#' @param seed Random seed
#' @param dataset Holdout set to assess: `test` (as in the normal assessment) or `validate`
#' @param requirecuda If TRUE (default), abort if CUDA is not available rather than running on CPU
#' @param resources Slurm launch resources. See \link[slurmcollie]{launch}. These take priority
#'    over the function's defaults.
#' @param local If TRUE, run locally; otherwise, spawn a batch run on Unity
#' @param trap If TRUE, trap errors in local mode; if FALSE, use normal R error handling
#' @param comment Optional slurmcollie comment
#' @importFrom slurmcollie launch get_resources
#' @export


unet_importance <- function(fitid, groups = NULL, n_repeats = 3, seed = 1, dataset = 'test', requirecuda = TRUE,
                            resources = NULL, local = FALSE, trap = TRUE, comment = NULL) {


   resources <- get_resources(resources, list(
      ncpus = 1,
      ngpus = 1,
      constraint = 'v100|l4|2080ti',
      partition.gpu = 'gpu-preempt,gpu',
      memory = 32,
      walltime = '02:00:00'
   ))

   unet_fit_dir(fitid)                                   # check the fit exists before launching

   if(is.null(comment))
      comment <- paste0('unet_importance (fitid: ', fitid, ')')

   launch('do_unet_importance', reps = fitid, repname = 'fitid',
          moreargs = list(groups = groups, n_repeats = n_repeats, seed = seed, dataset = dataset, requirecuda = requirecuda),
          local = local, trap = trap, resources = resources, comment = comment)
}


#' Run permutation importance for a U-Net fit (batch worker)
#'
#' Called by [unet_importance()].
#'
#' @param fitid Id of a U-Net fit in the fits database
#' @param groups Custom channel groups, or NULL
#' @param n_repeats Number of permutations for each group
#' @param seed Random seed
#' @param dataset Holdout set: `test` or `validate`
#' @param requirecuda If TRUE, abort if CUDA is not available
#' @keywords internal


do_unet_importance <- function(fitid, groups = NULL, n_repeats = 3, seed = 1, dataset = 'test', requirecuda = TRUE) {


   cuda_check(requirecuda)
   unet_perm_importance(unet_fit_dir(fitid), groups = groups, n_repeats = n_repeats, seed = seed, dataset = dataset)
   invisible()
}


#' Fit directory for a U-Net fit
#'
#' @param fitid Id of a U-Net fit in the fits database
#' @returns Path to `<unetdir>/<model>/<result>`
#' @keywords internal


unet_fit_dir <- function(fitid) {


   load_database('fdb')
   frow <- match(fitid, the$fdb$id)
   if(is.na(frow))
      stop('Fit id ', fitid, ' is not present in the fits database')
   if(the$fdb$method[frow] != 'unet')
      stop('Fit ', fitid, ' is not a U-Net fit')
   fit_dir <- file.path(resolve_dir(the$unetdir, the$fdb$site[frow]), the$fdb$datafile[frow])
   if(!dir.exists(fit_dir))
      stop('Fit directory ', fit_dir, ' for fit ', fitid, ' not found')
   fit_dir
}
