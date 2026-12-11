#' Drop field shapes flagged as errors in the field data errors report
#'
#' Reads the errors report (`errors_report.csv` in the parameters directory, or the file named
#' by `errors_report` in the `gather` block of `pars.yml`) and drops field shapes with
#' `severity = ERROR`. Warnings are kept.
#'
#' The report's `fid` and `fids_in_shape` refer to rows of raw GPS points before they were
#' assembled into shapes, so they don't match anything in the transects GeoPackage. Instead,
#' shapes are matched on `layer` and `shape_number` (`polygonnum` in the field data). As a
#' sanity check, the report's `point_number` should fall within the shape's `minpointnum` to
#' `maxpointnum`; mismatches are reported but the shape is still dropped.
#'
#' Requires `field_style = transects` (the field data must have `layer` and `polygonnum`).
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
   if(is.null(shp$layer) || is.null(shp$polygonnum))
      stop('drop_errors requires field data with layer and polygonnum (field_style = transects)')

   e <- read.csv(f, fileEncoding = 'UTF-8-BOM')
   names(e) <- tolower(names(e))
   e <- e[toupper(e$severity) == 'ERROR' & toupper(e$site) == toupper(site), ]
   if(nrow(e) == 0) {
      message('   No errors in ', basename(f), ' for site ', toupper(site))
      return(shp)
   }

   key <- paste(shp$layer, shp$polygonnum, sep = '|')
   ekey <- unique(paste(e$layer, e$shape_number, sep = '|'))
   i <- match(paste(e$layer, e$shape_number, sep = '|'), key)

   ok <- !is.na(i)                                                            # sanity check: point_number within shape
   bad_pt <- ok & !is.na(e$point_number) &
      (e$point_number < shp$minpointnum[i] | e$point_number > shp$maxpointnum[i])
   if(any(bad_pt, na.rm = TRUE))
      message('   *** ', sum(bad_pt, na.rm = TRUE), ' error rows have point numbers outside their shape\'s ',
              'point range (dropping anyway): ',
              paste0(e$layer[which(bad_pt)], ' shape ', e$shape_number[which(bad_pt)], collapse = ', '))

   drop <- key %in% ekey
   n <- table(e$error_type[!duplicated(paste(e$layer, e$shape_number))])
   message('   Dropping ', sum(drop), ' field shapes flagged as errors in ', basename(f), ' (',
           paste0(names(n), ': ', n, collapse = ', '), ')')
   if(any(!ok))
      message('   *** ', length(unique(paste(e$layer, e$shape_number)[!ok])),
              ' error shapes not found in field data: ',
              paste(unique(paste0(e$layer[!ok], ' shape ', e$shape_number[!ok])), collapse = ', '))

   shp[!drop, ]
}
