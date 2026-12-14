#' Select channels for training from `use_orthos`
#'
#' `use_orthos` (usually in the train `.yml`) lists a subset of the model's `orthos` to train
#' on, so data can be prepped once for a full set of variables and trained on reduced sets.
#' Each entry is either an ortho name (all of its bands), or `<ortho>:<band>` for a single
#' band, e.g., `17Jun22_ESS_Mid_Mica_Ortho:4`. Ortho names may omit `.tif`. Channels keep
#' their order in the prepped data.
#'
#' @param config Model config, with train config merged in
#' @param patches_dir Directory with prepped patches (`set1`, `set2`, ...)
#' @returns Character vector of channel names (`<ortho>:<band>`) to train on, or NULL to use all
#' @keywords internal


unet_use_orthos <- function(config, patches_dir) {


   if(is.null(config$use_orthos))
      return(NULL)

   use <- trimws(as.character(unlist(config$use_orthos)))
   is_band <- grepl(':[0-9]+$', use)                                          # <ortho>:<band> entries
   ortho <- unet_ortho_files(sub(':[0-9]+$', '', use))                         # ortho part, with .tif
   band <- ifelse(is_band, sub('.*:', '', use), NA)

   if(is.null(config$orthos))
      stop('Model has no orthos. use_orthos goes in the train .yml, and selects a subset of the model\'s orthos.')

   orthos <- unet_ortho_files(config$orthos)
   bad <- unique(ortho[!ortho %in% orthos])
   if(length(bad) > 0)
      stop('use_orthos includes orthos that aren\'t in the model\'s orthos:\n   ', paste(bad, collapse = '\n   '))

   meta_file <- file.path(patches_dir, 'set1', paste0(config$site, '_metadata.json'))
   if(!file.exists(meta_file))
      stop('Prepped data not found (', meta_file, '). Run unet_prep first.')
   all_names <- unlist(jsonlite::read_json(meta_file)$channel_names)
   if(is.null(all_names))
      stop('Prepped data in ', patches_dir, ' has no channel names, so use_orthos can\'t select channels. Rerun unet_prep.')
   all_orthos <- sub(':[0-9]+$', '', all_names)

   want <- c(all_names[all_orthos %in% ortho[!is_band]],                     # every band of whole-ortho entries
             if(any(is_band)) paste0(ortho[is_band], ':', band[is_band]))      # plus single bands (guard: paste0 of empty vectors gives ':')
   missing <- unique(want[!want %in% all_names])
   if(length(missing) > 0)
      stop('use_orthos selects channels that aren\'t in the prepped data (bad band number, or rerun unet_prep?):\n   ',
           paste(missing, collapse = '\n   '))
   sel <- all_names[all_names %in% want]                                      # keep prepped order

   message('Training on ', length(sel), ' of ', length(all_names), ' channels (use_orthos):')
   for(o in unique(sub(':[0-9]+$', '', sel))) {
      b <- sub('.*:', '', sel[startsWith(sel, paste0(o, ':'))])
      n <- sum(all_orthos == o)
      message('   ', o, if(length(b) < n) paste0(' (band', ifelse(length(b) == 1, ' ', 's '), paste(b, collapse = ', '), ' of ', n, ')') else '')
   }

   sel
}
