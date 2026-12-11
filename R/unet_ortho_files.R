#' Clean up the list of orthos in a U-Net config
#'
#' Adds `.tif` to any ortho name that's missing it, and checks that all orthos exist in the
#' site's flights directory, reporting every missing file at once so a typo fails at the
#' start of a run, not partway through.
#'
#' @param orthos Vector (or list, as read from YAML) of ortho file names
#' @param fpath Flights directory for the site. If NULL, just add `.tif`; don't check that files exist.
#' @returns Character vector of ortho file names, all ending in `.tif`
#' @keywords internal


unet_ortho_files <- function(orthos, fpath = NULL) {


   orthos <- trimws(as.character(unlist(orthos)))
   bare <- !grepl('\\.tif$', orthos, ignore.case = TRUE)
   orthos[bare] <- paste0(orthos[bare], '.tif')                               # add missing .tif

   if(is.null(fpath))
      return(orthos)

   missing <- orthos[!file.exists(file.path(fpath, orthos))]
   if(length(missing) > 0)
      stop(length(missing), ' ortho', ifelse(length(missing) == 1, '', 's'), ' in U-Net config not found in ', fpath, ':\n   ',
           paste(missing, collapse = '\n   '))

   orthos
}
