#' Assess a model fit from validation data
#' 
#' Provide a model assessment. Normally called by `fit`, but may be called separately for models applied to new sites.
#'
#' Called by `do_fit`, but also may be called by the user. Either provide `fitid` for
#' the model you want to assess (the normal approach), or `model`, a list with necessary
#' arguments (the approach used by `do_fit`, because the model is not yet in the database).
#' When you call `assess` from the console, the fits database is not updated with the new
#' assessment.
#' 
#' You may supply `newdata` to assess a model on sites different from what the model
#' was built on. `newdata` is a data frame that conforms to the data the model was 
#' built on. (***how exactly***?)
#' 
#' Assessments are returned invisibly; by default, they are printed to the console.
#' 
#' **Explanations**
#' 
#' ***1. Model info***
#' - Model fit id and name, if supplied
#' - Number of variables fit
#' - Sample size for training and validation holdout set. The confusion matrix and all statistics are 
#'   derived from the holdout set.
#' - Correct classification rate, the percent of cases that were predicted correctly.
#' - Kappa, a refined version of the CCR that takes the probability of chance agreement into account.
#' 
#' ***2. Confusion matrix***
#' - Shows which classification errors were made. Values falling on the diagonal were predicted correctly. 
#'   
#' ***3. Overall statistics***
#' - *Accuracy* is the correct classification rate (also known as CCR), the percent of cases that fall on 
#'   the diagonal in the confusion matrix.
#' - The *No Information Rate* is the CCR you'd get if you always bet the majority class. 
#' - *Kappa* is a refined version of the CCR that takes the probability of chance agreement into account.
#' - *McNemar's test* only applies to two-class data.
#' 
#' ***4. Statistics by class***
#' - Lists the following statistics for each of the subclasses.
#'   These all scale from 0 to 1, with 1 generally indicating higher performance (except for prevalence, 
#'   detection rate, and detection prevalence).
#'   
#'   - *Precision*, the proportion of cases predicted to be in the class that actually were (true positives / 
#'     (true positives + false positives))
#'   - *Recall*, the proportion of cases actually in the class that were predicted to be in the class (true positives / 
#'     (true positives + false negatives))
#'   - *F1*, the harmonic mean of precision and recall; a combined metric of model performance
#'   - *Prevalence*, the proportion of all cases that are in this class
#'   - *Detection Rate*, the proportion of all cases that are correctly predicted to be in this class
#'   - *Detection Prevalence*, the proportion of all cases predicted to be in this class
#'   - *Balanced Accuracy*, mean of true positive rate and true negative rate; a combined metric of model performance
#'   - *AUC* (Area Under the Curve) is the probability that the model, for a particular class, when given a 
#'     random case in the class and a random case from another class, will rate the case in the class higher. 
#'     Unlike the other statistics, AUC is independent of the particular cutpoint chosen, and is telling us
#'     about the performance of the probabilities produced by the model.
#'     
#' ***5. Variable importance***
#' - Scaled from 0 to 100, gives the relative contribution of each variable to the model fit.
#'   Less-important variables will be trimmed based on the top_importance option.
#'   Note that variables are imagery bands, not an entire orthoimage; thus, for
#'   instance, an RGB true color image represents three variables, any of which
#'   may come into the model separately.
#' 
#' @param fitid id of a model in the fits database. If using this, omit `model`, as the model info will be 
#'    extracted from the database.
#' @param model Only when called by do_fit; named list of:
#'  \describe{
#'    \item{fit}{model fit object}
#'    \item{confuse}{Confusion matrix}
#'    \item{nvalidate}{Number of cases in validation set}
#'    \item{id}{Model id}
#'    \item{name}{Model name}
#'  }
#' @param newdata An alternate validation set (e.g., from a different site). Variables
#'    must conform with the original dataset.
#' @param site One or more site names, for display only
#' @param top_importance Number of variables to keep for variable importance
#' @param summary Print model summary info if TRUE
#' @param confusion Print the confusion matrix and complete statistics if TRUE
#' @param importance Print variable importance if TRUE. For U-Net fits, print permutation
#'    importance (from [unet_importance()] or `train(..., importance = TRUE)`) if it's been run
#' @param freq Print empirical class frequency table (number of cases from training
#'    and holdout data by class) if TRUE
#' @param quiet If TRUE, don't print anything; just silently return stuff
#' @returns Invisibly, a named list of
#'   \describe{
#'     \item{confusion}{Confusion matrix and complete statistics}
#'     \item{importance}{Variable importance data frame}
#' }
#' @importFrom stats predict
#' @export


assess <- function(fitid = NULL, model = NULL, newdata = NULL, site = NULL,
                   top_importance = 20, summary = TRUE, confusion = TRUE, 
                   importance = TRUE, freq = TRUE, quiet = FALSE) {
   
   
   if(!is.null(fitid)) {
      load_database('fdb')
      frow <- match(fitid, the$fdb$id)              # find our row in the fit database
      if(is.na(frow))
         stop('Fit id ', fitid, ' is not present in the fits database')

      if(the$fdb$method[frow] == 'unet') {           # U-Net: just print the summary file
         sf <- file.path(the$modelsdir, paste0('fit_', fitid, '_summary.txt'))
         if(!file.exists(sf))
            stop('Summary file ', sf, ' for fit ', fitid, ' is missing')
         lines <- readLines(sf)
         if(!quiet)
            cat(lines, sep = '\n')
         pf <- file.path(resolve_dir(the$unetdir, the$fdb$site[frow]), the$fdb$datafile[frow], 'permutation_importance.csv')
         if(importance & !quiet & file.exists(pf))                 # permutation importance, if it's been run
            print_perm_importance(utils::read.csv(pf, stringsAsFactors = FALSE))
         return(invisible(lines))
      }

      site <- the$fdb$site[frow]

      ef <- file.path(the$modelsdir, paste0('fit_', fitid, '_extra.RDS'))
      if(!file.exists(ef))
         stop('Sidecar file ', ef, ' for fit ', fitid, ' is missing. You could try fitpurge(undo = ', fitid, ')')
      extra <- readRDS(ef)

      model <- list(fit = extra$model_object,
                    confuse = extra$confuse,
                    nvalidate = the$fdb$holdout[frow],
                    id = fitid,
                    name = the$fdb$name[frow])
   }
   
   confuse <- model$confuse

   if(!is.null(newdata)) {                                           # if new data have been passed,
      y <- stats::predict(model$fit, newdata = newdata)              #    we'l work with it
      model$nvalidate <- nrow(newdata)                               #    update number of validation cases
      
      levs <- union(levels(droplevels(y)), levels(droplevels(newdata$subclass)))
      levs <- levs[order(as.numeric(levs))]
      
      valid <- factor(newdata$subclass, levels = levs)               # validation data
      test <- factor(y, levels = levs)                               # predictions

      confuse <- unconfuse(confusionMatrix(test, valid, 
                                           mode = 'prec_recall'))    #    and build the new confusion matrix
   }
   
   info <- paste0('Model ', model$id, ifelse(nchar(model$name) > 0, paste0(' (', model$name, ')'), ''))
   if(!is.null(site))
      info <- paste0(info, ', site', ifelse(length(site) > 1, 's', ''), ': ', paste(toupper(site), collapse = ', '))
   lines <- strrep('-', nchar(info))
   info <- paste('\n', lines, info, lines, sep = '\n')
   info <- paste0(info, '\n', sum(!names(model$fit$train) %in% c('site', 'subclass', '.outcome')), ' variables')
   info <- paste0(info, '\nn = ', dim(model$fit$train)[1], ' (training), ', model$nvalidate, ' (validation)')
   info <- paste0(info, '\nCorrect classification rate (CCR) = ', round(confuse$overall['Accuracy'] * 100, 2), '%')  
   info <- paste0(info, '\nKappa = ', round(confuse$overall['Kappa'], 4), '\n\n')
   
   
   varimp <- varImp(model$fit)$importance                            # variable importance
   names(varimp) <- 'Importance'
   varimp <- varimp[order(varimp$Importance, decreasing = TRUE), , drop = FALSE][1:min(top_importance, nrow(varimp)), , drop = FALSE]
   varimp <- round(varimp, 2)
   
   
   train <- table(model$fit$trainingData$.outcome)                   # class frequencies
   validate <- colSums(confuse$table)
   tr <- data.frame(subclass = as.numeric(names(train)), training = as.vector(train))
   va <- data.frame(subclass = as.numeric(names(validate)), validation = as.vector(validate))
   classfreq <- merge(tr, va, all = TRUE)
   classfreq[is.na(classfreq)] <- 0
   
   
   if(summary & !quiet)
      cat(info)
   
   if(confusion & !quiet)
      print(confuse)
   
   if(importance & !quiet) {
      cat('\nVariable importance\n')
      print(varimp)
   }
   
   if(freq & !quiet) {
      cat('\nEmpirical class frequencies\n')
      print(classfreq, row.names = FALSE)
   }
   
   invisible(list(confusion = confuse, importance = varimp, classfreq = classfreq))
}


#' Print a compact permutation importance table
#'
#' @param imp Data frame from `permutation_importance.csv` (see [unet_perm_importance()])
#' @keywords internal


print_perm_importance <- function(imp) {


   w <- function(m, col) imp[imp$metric == m, col]
   grp <- w('Kappa', 'group')
   f1 <- imp[startsWith(imp$metric, 'F1_'), ]
   tab <- data.frame(group = grp,
                     type = w('Kappa', 'group_type'),
                     dCCR = round(100 * w('CCR', 'drop_mean'), 1),
                     dKappa = round(w('Kappa', 'drop_mean'), 3),
                     sd = round(w('Kappa', 'drop_sd'), 3),
                     dF1 = round(tapply(f1$drop_mean, factor(f1$group, levels = grp), mean, na.rm = TRUE), 3),
                     check.names = FALSE)
   names(tab)[3:6] <- c('CCR drop (%)', 'Kappa drop', 'SD', 'mean F1 drop')
   tab <- tab[order(tab$`Kappa drop`, decreasing = TRUE), ]

   cat(sprintf('\nPermutation importance (drop from baseline CCR = %.1f%%, Kappa = %.3f; %d repeats)\n',
               100 * w('CCR', 'baseline')[1], w('Kappa', 'baseline')[1], imp$n_repeats[1]))
   print(tab, row.names = FALSE)
   invisible(tab)
}
