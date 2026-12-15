#' Permutation importance for a trained U-Net fit
#'
#' Measures how much accuracy drops when groups of input channels are scrambled. For each
#' group, the group's channels are shuffled across patches (patch i gets the group's channels
#' from patch j, using the same permutation for every channel in the group). This keeps each
#' channel's spatial texture and distribution but breaks its link to the labels. The trained
#' models are used as-is (inference only), on the same holdout patches, cross-validation sets,
#' normalization and weights as the normal assessment in [do_train()]. Predictions are pooled
#' across cross-validation sets and scored with [unet_confusion_matrix()], as in `do_train`.
#'
#' Groups are built automatically from the channel names unless `groups` is supplied:
#' - `file`: one group per input file (each multiband ortho, NDVI, NDRE, DEM, ...)
#' - `layer`: all multiband orthos; all of each derived layer type (all NDVI, all NDRE, ...);
#'   all DEMs
#' - `flight`: everything from one flight (date and tide stage), e.g., the ortho with its NDVI
#'   and NDRE; the high-tide flight is one of these
#' - `all`: every channel (a sanity check: Kappa should drop to about 0)
#'
#' A group with exactly the same channels as an earlier one is dropped, and its type is added
#' to the earlier group's `group_type` (e.g., `file/layer` for a lone DEM).
#'
#' Results are written to `permutation_importance.csv` in the fit directory, with one row for
#' each group and metric (`CCR`, `Kappa`, `F1_<class>`): `group`, `group_type`, `channels`,
#' `n_repeats`, `metric`, `baseline`, `permuted_mean`, `drop_mean`, `drop_sd`. Drops are
#' baseline minus permuted, so positive drops mean the group matters. [assess()] prints a
#' compact version of this table for U-Net fits when the file exists.
#'
#' @param fit_dir Fit directory (`<unetdir>/<model>/<result>`)
#' @param groups Optional named list of custom channel groups, replacing the automatic ones. Each
#'    element is a vector of file names (all bands; `.tif` optional) and/or channel names
#'    (`<file>:<band>`), e.g., `list(summer = c('17Jun22_ESS_Mid_Mica_Ortho',
#'    '17Jun22_ESS_Mid_Mica_Ortho__NDVI'), red_edge = '17Jun22_ESS_Mid_Mica_Ortho.tif:4')`. The
#'    `all` group is always included.
#' @param n_repeats Number of permutations for each group
#' @param seed Random seed. Each cross-validation set, group, and repeat gets its own stream.
#' @param dataset Holdout set to assess: `test` (as in the normal assessment) or `validate`
#' @returns Invisibly, the importance data frame
#' @keywords internal


unet_perm_importance <- function(fit_dir, groups = NULL, n_repeats = 3, seed = 1, dataset = 'test') {


   cf <- list.files(fit_dir, pattern = '^unet_.*_config\\.json$', full.names = TRUE)
   if(length(cf) != 1)
      stop('Expected one unet_<SITE>_config.json in ', fit_dir, '; found ', length(cf))
   config <- jsonlite::read_json(cf, simplifyVector = TRUE)
   site <- tolower(sub('^unet_(.*)_config\\.json$', '\\1', basename(cf)))
   original_classes <- as.integer(config$original_classes)

   sets <- list.files(fit_dir, pattern = '^set[0-9]+$')
   sets <- sets[order(as.integer(sub('set', '', sets)))]
   model_files <- file.path(fit_dir, sets, paste0('unet_', toupper(site), '_final.pth'))
   sets <- sets[ok <- file.exists(model_files)]
   model_files <- model_files[ok]
   if(length(sets) == 0)
      stop('No trained models (set*/unet_', toupper(site), '_final.pth) found in ', fit_dir)
   patches_dir <- file.path(dirname(fit_dir), 'patches')


   # ---- Channels and groups ----
   channels <- unlist(config$channel_names)                                        # model's channels (use_orthos)
   if(is.null(channels)) {
      meta <- file.path(patches_dir, sets[1], paste0(site, '_metadata.json'))
      channels <- if(file.exists(meta)) unlist(jsonlite::read_json(meta)$channel_names)
   }
   if(is.null(channels))
      stop('No channel names in the fit config or prepped metadata; can\'t build channel groups. Rerun unet_prep.')
   if(length(channels) != config$in_channels)
      stop('Model has ', config$in_channels, ' channels, but channel names list ', length(channels))

   grp <- unet_channel_groups(channels, groups)
   message('Permutation importance for ', fit_dir, ': ', nrow(grp), ' groups x ', n_repeats,
           ' repeats, ', length(sets), ' cross-validation set', ifelse(length(sets) == 1, '', 's'), ' (', dataset, ' data)')
   for(g in seq_len(nrow(grp)))
      message('   ', grp$group[g], ' [', grp$group_type[g], ']: ', length(grp$idx[[g]]), ' channel',
              ifelse(length(grp$idx[[g]]) == 1, '', 's'))


   # ---- Predict with each group permuted, for each CV set ----
   reticulate::source_python(system.file('python', 'predict_unet.py', package = 'marshmap'))

   labels <- baseline <- list()
   permuted <- vector('list', nrow(grp) * n_repeats)                               # [group, repeat] -> list of per-set vectors
   dim(permuted) <- c(nrow(grp), n_repeats)
   for(g in seq_len(nrow(grp)))
      for(r in seq_len(n_repeats))
         permuted[[g, r]] <- list()

   for(i in seq_along(sets)) {
      res <- permutation_predict(
         model_file = model_files[i],
         data_dir   = file.path(patches_dir, sets[i]),
         site       = site,
         groups     = lapply(grp$idx, function(x) as.list(as.integer(x - 1))),    # 0-based for Python
         n_repeats  = as.integer(n_repeats),
         seed       = as.integer(seed),
         set_index  = as.integer(sub('set', '', sets[i])),
         dataset    = dataset
      )
      labels[[i]]   <- as.vector(res$labels)
      baseline[[i]] <- as.vector(res$baseline)
      p <- res$permuted
      for(g in seq_len(nrow(grp)))
         for(r in seq_len(n_repeats))
            permuted[[g, r]][[i]] <- p[g, r, ]
      rm(res, p)
      gc()
   }
   labels <- unlist(labels)


   # ---- Metrics, from the same confusion matrix code as do_train ----
   metrics <- function(preds) {
      cm <- unet_confusion_matrix(unet_class_factors(preds, labels, original_classes))
      f1 <- if(is.matrix(cm$byClass)) cm$byClass[, 'F1'] else cm$byClass['F1']
      list(cm = cm, m = c(CCR = unname(cm$overall['Accuracy']), Kappa = unname(cm$overall['Kappa']),
                          stats::setNames(as.numeric(f1), paste0('F1_', original_classes))))
   }

   base <- metrics(unlist(baseline))
   message(sprintf('Baseline (unpermuted): CCR = %.4f, Kappa = %.4f', base$m['CCR'], base$m['Kappa']))

   cmf <- file.path(fit_dir, 'confusion_matrix.rds')                               # check we reproduce the normal assessment
   if(file.exists(cmf) && dataset == 'test') {
      saved <- readRDS(cmf)
      if(identical(unclass(saved$table), unclass(base$cm$table)))
         message('Baseline reproduces the saved confusion matrix exactly')
      else
         warning('Baseline confusion matrix differs from saved confusion_matrix.rds (saved CCR = ',
                 round(saved$overall['Accuracy'], 4), ', Kappa = ', round(saved$overall['Kappa'], 4),
                 '). GPU nondeterminism, or the data have changed since training?')
   }

   rows <- list()
   for(g in seq_len(nrow(grp))) {
      pm <- sapply(seq_len(n_repeats), function(r) metrics(unlist(permuted[[g, r]]))$m)  # metrics x repeats
      pm <- matrix(pm, ncol = n_repeats, dimnames = list(names(base$m), NULL))
      drop <- base$m - pm
      rows[[g]] <- data.frame(group = grp$group[g], group_type = grp$group_type[g], channels = grp$channels[g],
                              n_repeats = n_repeats, metric = names(base$m), baseline = unname(base$m),
                              permuted_mean = unname(rowMeans(pm)), drop_mean = unname(rowMeans(drop)),
                              drop_sd = if(n_repeats > 1) unname(apply(drop, 1, stats::sd)) else NA_real_)
      k <- rows[[g]]$metric == 'Kappa'
      message(sprintf('   %-40s Kappa drop = %.4f (SD %.4f)', grp$group[g], rows[[g]]$drop_mean[k], rows[[g]]$drop_sd[k]))
   }
   imp <- do.call(rbind, rows)

   out <- file.path(fit_dir, 'permutation_importance.csv')
   utils::write.csv(imp, out, row.names = FALSE)
   message('Permutation importance written to ', out)

   invisible(imp)
}


#' Build channel groups for permutation importance
#'
#' @param channels Model channel names (`<file>:<band>`), in model order
#' @param groups Optional named list of custom groups (see [unet_perm_importance()])
#' @returns Data frame with `group`, `group_type`, `channels` (compact description), and list
#'    column `idx` (1-based channel indices)
#' @keywords internal


unet_channel_groups <- function(channels, groups = NULL) {


   files <- sub(':[0-9]+$', '', channels)
   ufiles <- unique(files)
   short <- function(f) sub('\\.tif$', '', f, ignore.case = TRUE)

   g <- list()                                                                     # list of list(name, type, idx)
   add <- function(name, type, idx) g[[length(g) + 1]] <<- list(name = name, type = type, idx = sort(unique(idx)))

   if(is.null(groups)) {
      for(f in ufiles)                                                             # file groups
         add(short(f), 'file', which(files == f))

      info <- do.call(rbind, lapply(ufiles, function(f) as.data.frame(parse_image_filename(f), stringsAsFactors = FALSE)))
      info$file <- ufiles
      derived <- grepl('__', ufiles)
      ortho <- !derived & !info$layer_type %in% c('DEM', 'lidar')

      if(any(ortho))                                                               # layer groups
         add('orthos', 'layer', which(files %in% ufiles[ortho]))
      for(lt in unique(info$layer_type[derived]))
         add(lt, 'layer', which(files %in% ufiles[derived & info$layer_type == lt]))
      for(lt in intersect(c('DEM', 'lidar'), info$layer_type))
         add(lt, 'layer', which(files %in% ufiles[info$layer_type == lt]))

      flight <- paste(info$date, info$tide)                                        # flight groups (date and tide stage)
      for(fl in unique(flight))
         add(fl, 'flight', which(files %in% ufiles[flight == fl]))
   }
   else {
      if(is.null(names(groups)) || any(names(groups) == ''))
         stop('Custom groups must be a named list')
      for(n in names(groups)) {
         x <- trimws(as.character(unlist(groups[[n]])))
         is_band <- grepl(':[0-9]+$', x)
         f <- unet_ortho_files(sub(':[0-9]+$', '', x))                             # add .tif where missing
         want <- c(channels[files %in% f[!is_band]],
                   if(any(is_band)) paste0(f[is_band], ':', sub('.*:', '', x[is_band])))   # guard: paste0 of empty vectors gives ':'
         bad <- c(f[!is_band][!f[!is_band] %in% files], want[!want %in% channels])
         if(length(bad) > 0)
            stop('Custom group ', n, ' includes files or channels that aren\'t in the model:\n   ', paste(unique(bad), collapse = '\n   '))
         add(n, 'custom', match(want, channels))
      }
   }
   add('ALL', 'all', seq_along(channels))

   key <- sapply(g, function(x) paste(x$idx, collapse = ','))                     # drop duplicates, merging types
   keep <- !duplicated(key)
   for(i in which(!keep)) {
      j <- match(key[i], key)
      if(!grepl(paste0('(^|/)', g[[i]]$type, '($|/)'), g[[j]]$type))
         g[[j]]$type <- paste0(g[[j]]$type, '/', g[[i]]$type)
   }
   g <- g[keep]

   describe <- function(idx) {                                                     # whole files by name, else file:bands
      parts <- character()
      for(f in unique(files[idx])) {
         b <- sub('.*:', '', channels[idx][files[idx] == f])
         parts <- c(parts, if(length(b) == sum(files == f)) short(f) else paste0(short(f), ':', paste(b, collapse = ',')))
      }
      paste(parts, collapse = '; ')
   }

   data.frame(group = sapply(g, `[[`, 'name'),
              group_type = sapply(g, `[[`, 'type'),
              channels = sapply(g, function(x) if(x$type == 'all') paste('all', length(channels), 'channels') else describe(x$idx)),
              idx = I(lapply(g, `[[`, 'idx')),
              stringsAsFactors = FALSE)
}
