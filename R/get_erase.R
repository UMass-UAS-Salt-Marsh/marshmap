#' Get erase polygons for a map
#'
#' Finds and reads the polygons used to erase bad areas (e.g., beaches and surf) from maps.
#' By default these are `erase.gpkg` (or `erase.shp`) in the site's shapefiles directory.
#'
#' @param erase TRUE to use the site's erase file if there is one, FALSE for no erasing, or the
#'    path to a shapefile or GeoPackage
#' @param site Three-letter site code
#' @param crs CRS to project the polygons to (e.g., the map's), or NULL to leave them as is
#' @returns SpatVector of erase polygons, or NULL if not erasing
#' @importFrom terra vect project
#' @keywords internal


get_erase <- function(erase, site, crs) {


   if(isFALSE(erase) || is.null(erase))
      return(NULL)
   if(isTRUE(erase)) {
      erase <- vector_file(resolve_dir(the$shapefilesdir, tolower(site)), 'erase', must_exist = FALSE)
      if(!file.exists(erase))
         return(NULL)
   }
   else if(!file.exists(erase))
      stop('Erase file not found: ', erase)

   message('Erasing areas in ', erase)
   v <- terra::vect(read_vector(erase))
   if(is.null(crs)) v else terra::project(v, crs)
}
