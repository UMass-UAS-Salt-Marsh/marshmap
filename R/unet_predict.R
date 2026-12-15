#' Predict with trained U-Net model
#'
#' @param model_file Path to trained model (.pth file)
#' @param data_dir Directory containing test numpy files
#' @param site Site name (e.g., 'rr')
#' @param dataset Which dataset to predict on ('test' or 'validate')
#' @returns List with predictions, labels, masks, and probabilities
#' @keywords internal


unet_predict <- function(model_file, data_dir, site, dataset = 'test') {
   
   
   # Check Python environment
   if (!reticulate::py_module_available('torch')) {
      stop('PyTorch not found. Check your Python environment.')
   }
   
   # Source Python script
   python_script <- system.file('python', 'predict_unet.py', package = 'marshmap')
   if (!file.exists(python_script)) {
      stop('predict_unet.py not found in inst/python/')
   }
   
   reticulate::source_python(python_script)
   
   # Call Python prediction function
   results <- predict_unet(
      model_file = model_file,
      data_dir = data_dir,
      site = site,
      dataset = dataset
   )
   
   # Convert to R format
   # Flatten to vectors for easier confusion matrix creation
   labeled_idx <- results$masks == 1
   f <- unet_class_factors(results$predictions[labeled_idx], results$labels[labeled_idx], results$original_classes)
   
   message('\nPrediction complete!')
   message('  Total labeled pixels: ', length(f$labels))
   message('  Overall CCR: ', round(100 * mean(f$predictions == f$labels), 2), '%')
   
   
   # Return as factors for caret::confusionMatrix
   list(
      predictions = f$predictions,
      labels = f$labels,
      predictions_array = results$predictions,  # Full arrays if needed
      labels_array = results$labels,
      masks_array = results$masks,
      probabilities = results$probabilities
   )
}



#' Map 0-based U-Net predictions and labels to factors of the original classes
#'
#' Used by [unet_predict()] and [unet_perm_importance()] so both build confusion matrices
#' from the same factors.
#'
#' @param preds Vector of 0-based predicted classes for labeled pixels
#' @param labels Vector of 0-based true labels for the same pixels
#' @param original_classes Original class numbers, in model order
#' @returns List of `predictions` and `labels`, factors with levels `original_classes`
#' @keywords internal


unet_class_factors <- function(preds, labels, original_classes) {


   pred_original <- original_classes[preds + 1]                   # +1 for R indexing
   label_original <- original_classes[labels + 1]

   valid <- label_original %in% original_classes                  # remove any that are still 255 (shouldn't happen but just in case)

   list(predictions = factor(pred_original[valid], levels = original_classes),
        labels = factor(label_original[valid], levels = original_classes))
}
