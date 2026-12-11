#' Select classes for training from `use_classes`
#'
#' `use_classes` (usually in the train `.yml`) lists a subset of the model's `classes` to train
#' on, so data can be prepped once with a complete set of classes and trained on fewer.
#' Pixels in the excluded classes are treated as unlabeled: they're left out of training,
#' validation, and test assessment, and the model can't predict those classes. Defaults to
#' `classes`.
#'
#' @param config Model config, with train config merged in
#' @param patches_dir Directory with prepped patches (`set1`, `set2`, ...)
#' @returns List of
#'   \item{classes}{classes to train on, in prepped order}
#'   \item{label_map}{for each prepped label (0 to n - 1), its new label, or 255 if excluded;
#'      NULL if all classes are used}
#' @keywords internal


unet_use_classes <- function(config, patches_dir) {


   classes <- as.integer(unlist(config$classes))
   if(is.null(config$use_classes))
      return(list(classes = classes, label_map = NULL))

   use <- as.integer(unlist(config$use_classes))
   bad <- use[!use %in% classes]
   if(length(bad) > 0)
      stop('use_classes includes classes that aren\'t in the model\'s classes: ', paste(bad, collapse = ', '))

   meta_file <- file.path(patches_dir, 'set1', paste0(config$site, '_metadata.json'))
   if(!file.exists(meta_file))
      stop('Prepped data not found (', meta_file, '). Run unet_prep first.')
   prepped <- as.integer(unlist(jsonlite::read_json(meta_file)$classes))
   if(length(prepped) == 0)
      stop('Prepped data in ', patches_dir, ' doesn\'t record its classes, so use_classes can\'t be applied. Rerun unet_prep.')
   if(!identical(prepped, classes))
      stop('Classes in prepped data (', paste(prepped, collapse = ', '), ') don\'t match the model\'s classes (',
           paste(classes, collapse = ', '), '). Rerun unet_prep.')

   keep <- prepped[prepped %in% use]                                         # prepped order
   label_map <- ifelse(prepped %in% use, match(prepped, keep) - 1L, 255L)

   message('Training on ', length(keep), ' of ', length(prepped), ' classes (use_classes): ', paste(keep, collapse = ', '),
           '; excluded (treated as unlabeled): ', paste(prepped[!prepped %in% use], collapse = ', '))

   list(classes = keep, label_map = as.integer(label_map))
}
