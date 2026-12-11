#' Drop field shapes flagged as errors in the field data errors report
#'
#' Reads the errors report (`errors_report.csv` in the parameters directory, or the file named
#' by `errors_report` in the `gather` block of `pars.yml`) and drops field shapes with
#' `severity = ERROR`. Warnings are kept.
#'
#' Shapes are matched on raw point fids: the report's `fids_in_shape` against the field data's
#' `SourceFIDs` (both comma-separated lists of the fids of the raw GPS points that make up each
#' shape). A shape is dropped if any of its source fids are in an error. As a sanity check,
#' matched shapes should have the same `layer` as the error; mismatches are reported but the
#' shape is still dropped. Errors that match no shape are reported.
#'
#' If the field data don't have `SourceFIDs` (older transects files), shapes are matched on
#' `layer` and `shape_number` (`polygonnum` in the field data) instead.
#'
#' Requires `field_style = transects`.
#'
#' @param shp `sf` field shapes for one site, from `read_field`
#' @param site Site abbreviation
#' @returns `shp` without the error shapes
#' @importFrom utils read.csv
#' @keywords internal


drop_field_errors <- function(shp, site) {


   f <- file.path(the$parsdir, if(is.null(the$gather$errors_report)) 'errors_report.csv' else the$gather$errors_report)
   if(!file.exists(f))
      stop('drop_errors = TRUE, but errors report ', f, ' not found')
   e <- read.csv(f, fileEncoding = 'UTF-8-BOM')
   names(e) <- tolower(names(e))
   e <- e[toupper(e$severity) == 'ERROR' & toupper(e$site) == toupper(site), ]
   if(nrow(e) == 0) {
      message('   No errors in ', basename(f), ' for site ', toupper(site))
      return(shp)
   }
   ename <- paste0(e$layer, ' shape ', e$shape_number)

   if(!is.null(shp$sourcefids)) {                                             # ---- match on raw point fids ----
      fids <- function(x)                                                     #    parse comma-separated fid lists
         lapply(strsplit(as.character(x), '[^0-9]+'), function(z) as.integer(z[z != '']))
      sf_ids <- fids(shp$sourcefids)
      ef_ids <- fids(ifelse(is.na(e$fids_in_shape) | e$fids_in_shape == '', e$fid, e$fids_in_shape))
      owner <- rep(seq_along(sf_ids), lengths(sf_ids))                        #    shape for each source fid
      flat <- unlist(sf_ids)
      hits <- lapply(ef_ids, function(z) unique(owner[flat %in% z]))          #    shapes for each error
      found <- lengths(hits) > 0
      drop <- seq_len(nrow(shp)) %in% unlist(hits)
      how <- 'SourceFIDs'

      if(!is.null(shp$layer)) {                                               #    sanity check: layers agree
         bad <- vapply(seq_along(hits), function(k)
            any(!is.na(shp$layer[hits[[k]]]) & shp$layer[hits[[k]]] != e$layer[k]), logical(1))
         if(any(bad))
            message('   *** ', sum(bad), ' errors matched shapes in a different layer (dropping anyway): ',
                    paste(ename[bad], collapse = ', '))
      }
   }
   else {                                                                     # ---- older files: match on layer and shape number ----
      if(is.null(shp$layer) || is.null(shp$polygonnum))
         stop('drop_errors requires field data with SourceFIDs, or layer and polygonnum (field_style = transects)')
      key <- paste(shp$layer, shp$polygonnum, sep = '|')
      ekey <- paste(e$layer, e$shape_number, sep = '|')
      found <- ekey %in% key
      drop <- key %in% ekey
      how <- 'layer and shape number'
   }

   n <- table(e$error_type)
   message('   Dropping ', sum(drop), ' field shapes for ', nrow(e), ' errors in ', basename(f),
           ' (', paste0(names(n), ': ', n, collapse = ', '), '), matched on ', how)
   if(any(!found))
      message('   *** ', sum(!found), ' errors not found in field data: ',
              paste(unique(ename[!found]), collapse = ', '))

   shp[!drop, ]
}
