#' Does a spatial object's horizontal CRS match a target CRS?
#'
#' Compares only the horizontal component, as `authority:code`, so a compound CRS such as
#' `EPSG:6491+5703` (NAD83(2011) / Massachusetts Mainland + NAVD88 height) matches `EPSG:6491`.
#' That's what matters for clipping, resampling, and rasterizing; we never transform vertical
#' datums here.
#'
#' @param x An `sf`, `sfc`, `crs`, `SpatRaster`, or `SpatVector` object, or a CRS string
#' @param target Target CRS string, e.g., `EPSG:6491+5703` or `EPSG:26986`
#' @returns TRUE if the horizontal CRS of `x` matches that of `target`
#' @importFrom sf st_crs
#' @keywords internal


crs_matches <- function(x, target) {


   horiz_crs(x) == horiz_crs(target)
}



#' Horizontal CRS of a spatial object as `authority:code`
#'
#' @param x An `sf`, `sfc`, `crs`, `SpatRaster`, or `SpatVector` object, or a CRS string
#' @returns Horizontal CRS as a string, e.g., `EPSG:6491`
#' @importFrom sf st_crs
#' @keywords internal


horiz_crs <- function(x) {


   w <- if(inherits(x, c('sf', 'sfc', 'crs')))
      st_crs(x)$wkt
   else if(is.character(x))
      x
   else
      terra::crs(x)

   d <- terra::crs(w, describe = TRUE)
   paste(d$authority, d$code, sep = ':')
}



#' Stop if a spatial object's horizontal CRS doesn't match a reference
#'
#' Use wherever vectors meet rasters (or rasters meet each other) outside of `gather`.
#' Projection mismatches are always fatal: we never warn and continue, and never reproject
#' here. Reprojection belongs in `gather`. An unknown CRS counts as a mismatch.
#'
#' @param x An `sf`, `sfc`, `crs`, `SpatRaster`, or `SpatVector` object, or a CRS string
#' @param ref Reference object or CRS string, as for `x`
#' @param what Description of `x` for the error message, e.g., a file name
#' @param against Description of `ref` for the error message
#' @returns `x`, invisibly
#' @keywords internal


check_crs <- function(x, ref, what = 'data', against = 'reference') {


   if(!crs_matches(x, ref))
      stop('Projection mismatch: ', what, ' is ', horiz_crs(x), ' but ', against, ' is ',
           horiz_crs(ref), '. Projections must match exactly; reprojection is only done in gather.',
           call. = FALSE)
   invisible(x)
}



#' Check a vector against a raster, and return it as a SpatVector labeled with the raster's CRS
#'
#' Stops on any horizontal CRS mismatch (see [check_crs]). When the CRSs match, the vector is
#' given the raster's exact CRS definition so terra doesn't complain about cosmetic WKT
#' differences. This relabels; it never transforms coordinates.
#'
#' @param v An `sf` or `SpatVector` object
#' @param r A `SpatRaster`
#' @param what Description of `v` for the error message
#' @param against Description of `r` for the error message
#' @returns A `SpatVector`
#' @importFrom terra vect
#' @keywords internal


match_vect <- function(v, r, what = 'vector', against = 'raster') {


   check_crs(v, r, what, against)
   if(!inherits(v, 'SpatVector'))
      v <- vect(v)
   terra::crs(v) <- terra::crs(r)
   v
}



#' Turn terra's "CRS do not match" warnings into errors
#'
#' A backstop around spatial operations: terra warns and carries on when CRSs differ, which
#' silently gives garbage. This makes any such warning fatal.
#'
#' @param expr Expression to evaluate
#' @returns The value of `expr`
#' @keywords internal


strict_crs <- function(expr) {


   withCallingHandlers(expr,
                       warning = function(w)
                          if(grepl('CRS do not match', conditionMessage(w), fixed = TRUE))
                             stop('Projection mismatch: ', conditionMessage(w), call. = FALSE))
}



#' Allowed target projections for marshmap results
#'
#' Results are in EPSG:26986 (NAD83 / Massachusetts Mainland, legacy EPA data) or EPSG:6491
#' (NAD83(2011) / Massachusetts Mainland; compound EPSG:6491+5703 is fine). Stops on anything else.
#'
#' @param target Target CRS string
#' @returns `target`, invisibly
#' @keywords internal


check_target_crs <- function(target) {


   allowed <- c('EPSG:26986', 'EPSG:6491')
   if(!horiz_crs(target) %in% allowed)
      stop('Target projection ', target, ' (', horiz_crs(target), ') is not allowed. Use one of ',
           paste(allowed, collapse = ' or '), '.', call. = FALSE)
   invisible(target)
}
