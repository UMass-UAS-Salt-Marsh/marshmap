#' Write summary.txt for a training run
#'
#' @param model Model name (base name of the .yml file)
#' @param train Train file name, or NULL
#' @param fit_dir Full path to the results directory
#' @param config Config list (merged model + train parameters)
#' @param cm caret confusionMatrix object (combined across all CVs)
#' @param cv_ccr Numeric vector of per-CV test CCR (0-1 scale)
#' @keywords internal


write_train_summary <- function(model, train, fit_dir, config, cm, cv_ccr, fitid = NULL) {


   classes    <- as.character(config$classes)
   overall_ccr <- cm$overall['Accuracy'] * 100
   kappa      <- cm$overall['Kappa']
   cv_range   <- sprintf('%d\u2013%d%%', round(min(cv_ccr) * 100), round(max(cv_ccr) * 100))

   # F1 per class (byClass is a matrix when >2 classes, named vector when 2)
   f1 <- if (is.matrix(cm$byClass)) cm$byClass[, 'F1'] else cm$byClass['F1']
   f1_str <- paste(sprintf('%.2f', f1), collapse = ' ')

   # Per-class CCR and pixel counts from confusion matrix table
   tbl        <- cm$table
   class_ccr  <- diag(tbl) / colSums(tbl) * 100   # sensitivity = per-class CCR
   class_npix <- colSums(tbl)                       # reference pixels per class

   # Poly and pixel counts (saved by do_unet_prep; use set 1 as representative)
   patches_dir      <- file.path(dirname(fit_dir), 'patches')
   poly_counts_path <- file.path(patches_dir, 'set1', 'poly_counts.rds')
   pix_counts_path  <- file.path(patches_dir, 'set1', 'pixel_counts.rds')
   pc  <- NULL
   pxc <- NULL
   if (file.exists(poly_counts_path)) {
      pc <- readRDS(poly_counts_path)
   } else {
      message('poly_counts.rds not found at ', poly_counts_path, '; poly counts omitted from summary')
   }
   if (file.exists(pix_counts_path)) {
      pxc <- readRDS(pix_counts_path)
   } else {
      message('pixel_counts.rds not found at ', pix_counts_path, '; patch pixel counts omitted from summary')
   }

   # Summary polys line (aggregate, kept for quick reference)
   if (!is.null(pc)) {
      fmt_counts <- function(tbl) paste(as.integer(tbl[classes]), collapse = '/')
      poly_line <- sprintf('   - polys: %s (train: %s, test: %s)',
                           fmt_counts(pc$total), fmt_counts(pc$train), fmt_counts(pc$test))
   } else {
      poly_line <- NULL
   }

   # Header
   m      <- paste0('Model: ', model)
   id_ln  <- if (!is.null(fitid)) paste0('fitid: ', fitid) else NULL
   dashes <- strrep('-', max(nchar(m), if (!is.null(id_ln)) nchar(id_ln) else 0))
   lines  <- c(dashes)
   if (!is.null(id_ln))
      lines <- c(lines, id_ln)
   lines <- c(lines, m, dashes, '')
   if (!is.null(train))
      lines <- c(lines, paste0('Train: ', train))
   lines <- c(lines, paste0('Result: ', fit_dir), '')

   # Site / classes / years / polys
   lines <- c(lines,
      sprintf('   - site: %s',         toupper(config$site)),
      sprintf('   - classes: [%s]%s',  paste(classes, collapse = ','),
              if(!is.null(config$prep_classes) && !identical(as.integer(unlist(config$prep_classes)), as.integer(classes)))
                 sprintf(' (use_classes; prepped with [%s])', paste(unlist(config$prep_classes), collapse = ',')) else ''),
      sprintf('   - train years: %s',  paste(config$years, collapse = ' '))
   )
   if (!is.null(poly_line))
      lines <- c(lines, poly_line)
   lines <- c(lines, '')

   # Overall metrics
   lines <- c(lines,
      sprintf('   - CCR = %.1f, range = %s, Kappa = %.2f', overall_ccr, cv_range, kappa),
      sprintf('   - F1 for %s: %s', paste(classes, collapse = ' '), f1_str),
      ''
   )

   # Per-class: CCR, F1, confusion-matrix pixels, and (if available) polys + patch pixels
   get_poly <- function(cls, split) {
      if (is.null(pc)) return(NA_integer_)
      v <- pc[[split]][cls]
      if (is.na(v)) 0L else as.integer(v)
   }
   get_pix <- function(cls, split) {
      if (is.null(pxc)) return(NA_integer_)
      v <- pxc[[split]][cls]
      if (is.na(v)) 0L else as.integer(v)
   }

   lines <- c(lines, '   - Per-class:')
   for (k in seq_along(classes)) {
      cls <- classes[k]
      tr_poly <- get_poly(cls, 'train');  te_poly <- get_poly(cls, 'test')
      tr_pix  <- get_pix(cls,  'train');  te_pix  <- get_pix(cls,  'test')

      extra <- if (!is.null(pc) && !is.null(pxc)) {
         sprintf(' (%s/%s polys, %s/%s pix)',
                 tr_poly, te_poly,
                 format(tr_pix, big.mark = ','), format(te_pix, big.mark = ','))
      } else if (!is.null(pc)) {
         sprintf(' (%s/%s polys)', tr_poly, te_poly)
      } else ''

      lines <- c(lines, sprintf('      Class %s: %.2f%%, F1 = %.2f, n = %s%s',
                                cls, class_ccr[k], f1[k],
                                format(class_npix[k], big.mark = ','), extra))
   }

   # CCR per cross-validation
   lines <- c(lines, '', '   - CCR per cross-validation:')
   for (i in seq_along(cv_ccr))
      lines <- c(lines, sprintf('      CV %d: %.2f%%', i, cv_ccr[i] * 100))
   lines <- c(lines,
      sprintf('      Mean: %.2f%%', mean(cv_ccr) * 100),
      ''
   )

   # Normalized confusion matrices (% total, rowwise, colwise) side by side
   cls        <- colnames(tbl)
   n_cls      <- length(cls)

   norm_total <- tbl / sum(tbl) * 100
   norm_row   <- sweep(tbl, 1, rowSums(tbl), '/') * 100
   norm_col   <- sweep(tbl, 2, colSums(tbl), '/') * 100

   cell_w     <- max(nchar(sprintf('%.1f', c(norm_total, norm_row, norm_col))),
                     nchar(cls), nchar('Pred')) + 2
   block_w    <- cell_w * (n_cls + 1)
   gap        <- '   '

   make_cmblock <- function(mat) {
      ref_hdr <- paste0(strrep(' ', cell_w), 'Reference')
      col_hdr <- paste0(formatC('Pred', width = cell_w),
                        paste(formatC(cls, width = cell_w), collapse = ''))
      rows <- vapply(seq_len(nrow(mat)), function(k)
         paste0(formatC(rownames(mat)[k], width = cell_w),
                paste(formatC(sprintf('%.1f', mat[k, ]), width = cell_w), collapse = '')),
         character(1))
      c(ref_hdr, col_hdr, rows)
   }

   b1 <- make_cmblock(norm_total)
   b2 <- make_cmblock(norm_row)
   b3 <- make_cmblock(norm_col)

   pad <- function(s) formatC(s, width = block_w, flag = '-')

   title_line <- paste0(pad('% of total pixels'), gap,
                        pad('% of row (precision)'), gap,
                        '% of column (recall)')
   body_lines <- vapply(seq_along(b1), function(i)
      paste0(pad(b1[i]), gap, pad(b2[i]), gap, b3[i]),
      character(1))

   lines <- c(lines,
      'Normalized Confusion Matrices',
      '',
      title_line,
      '',
      body_lines,
      '')

   # Confusion matrix (captured from print)
   lines <- c(lines, capture.output(print(cm)), '')

   # Parameters section
   reclass_val <- config$reclass
   if (is.null(reclass_val) || identical(reclass_val, ''))
      reclass_val <- 'NULL'

   encoder_weights_val <- config$encoder_weights
   if (is.null(encoder_weights_val))
      encoder_weights_val <- 'NULL'

   use <- if(is.null(config$use_orthos)) NULL else unet_ortho_files(config$use_orthos)
   lines <- c(lines,
      'Parameters',
      if(is.null(use)) '   - images:' else paste0('   - images (training on ', length(use), ' of ', length(config$orthos), ', marked *, from use_orthos):')
   )
   for (o in unet_ortho_files(config$orthos))
      lines <- c(lines, paste0('      - ', o, if(!is.null(use) && o %in% use) ' *' else ''))

   param_pairs <- list(
      patch                  = config$patch,
      depth                  = config$depth,
      reclass                = reclass_val,
      holdout_col            = config$holdout_col,
      overlap                = config$overlap,
      cv                     = config$cv,
      n_epochs               = config$n_epochs,
      encoder_name           = config$encoder_name,
      encoder_weights        = encoder_weights_val,
      learning_rate          = config$learning_rate,
      weight_decay           = config$weight_decay,
      class_weighting        = sprintf("'%s'", config$class_weighting),
      batch_size             = config$batch_size,
      gradient_clip_max_norm = config$gradient_clip_max_norm,
      use_ordinal            = config$use_ordinal
   )
   if (!is.null(config$lr_schedule) && config$lr_schedule != 'none') {         # only listed when used, so older summaries compare cleanly
      param_pairs$lr_schedule <- config$lr_schedule
      param_pairs$lr_min      <- if (is.null(config$lr_min)) 0 else config$lr_min
   }
   if (identical(config$checkpoint, 'best_val')) {                              # only listed when used
      param_pairs$checkpoint <- sprintf('best_val (validation %s)', if (is.null(config$best_metric)) 'loss' else config$best_metric)
      if (!is.null(config$best_epochs))
         param_pairs$best_epochs <- paste(config$best_epochs, collapse = ', ')
   }

   lines <- c(lines, '')
   for (nm in names(param_pairs))
      lines <- c(lines, sprintf('   - %s: %s', nm, param_pairs[[nm]]))

   writeLines(lines)                                        # print to log
   summary_path <- file.path(fit_dir, 'summary.txt')
   writeLines(lines, summary_path)
   message('Summary written to: ', summary_path)

   invisible(lines)
}
