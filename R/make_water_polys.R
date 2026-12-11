#' Make synthetic water polygons from a thresholded image
#'
#' First step in replacing field water samples with synthetic ones. Thresholds a gathered
#' image (e.g., NIR from a high-tide orthophoto), drops patches smaller than the minimum mapping
#' unit, fills holes smaller than `hole_mmu` (e.g., sun glint speckles in pools), trims the
#' result inward, and writes `<SITE>_water_polys.gpkg` in the site's shapefiles
#' directory, with every poly assigned the default `subclass`. The second step,
#' [make_water_plots()], scatters circular plots in these polys and merges them into the field
#' transects.
#'
#' To assign water subclasses by photo interpretation, run this, edit `subclass` in
#' `<SITE>_water_polys.gpkg` in GIS, then run [make_water_plots()]. `gather(make_water = TRUE)`
#' never overwrites labeled polys, so your labels survive a fresh gather. This function won't
#' overwrite labeled polys either, unless `replace = TRUE`.
#'
#' Parameters are in the `make_water` block in `pars.yml`, nested by site; see [water_pars()].
#' Parameters used here are `source`, `band`, `threshold`, `lessthan`, `mmu`, `hole_mmu`, `trim`, and
#' `subclass`. The source image must already have been gathered.
#'
#' @param site One or more site names, using 3 letter abbreviation
#' @param replace If TRUE, replace existing water polys even if they've been labeled
#' @param resources Slurm launch resources. See \link[slurmcollie]{launch}. These take priority
#'    over the function's defaults.
#' @param local If TRUE, run locally; otherwise, spawn a batch run on Unity
#' @param trap If TRUE, trap errors in local mode; if FALSE, use normal R error handling. Use this
#'   for debugging. Has no effect if local = FALSE.
#' @param comment Optional slurmcollie comment
#' @importFrom slurmcollie launch get_resources
#' @export


make_water_polys <- function(site, replace = FALSE, resources = NULL, local = FALSE, trap = TRUE,
                             comment = NULL) {


   site <- get_sites(site)$site

   resources <- get_resources(resources, list(
      ncpus = 1,
      memory = 64,
      walltime = '02:00:00'
   ))

   if(is.null(comment))
      comment <- paste0('make_water_polys ', paste(site, collapse = ', '))

   launch('do_make_water_polys', reps = site, repname = 'site',
          moreargs = list(replace = replace),
          local = local, trap = trap, resources = resources, comment = comment)
}



#' Make synthetic water polygons for a site
#'
#' Worker for [make_water_polys()]; also called by [do_gather()] when `make_water = TRUE`.
#'
#' @param site Site abbreviation
#' @param replace If TRUE, replace existing water polys even if they've been labeled
#' @param if_needed If TRUE (used by `gather`), only make polys if they don't exist or were made
#'    with different parameters. Labeled polys made with different parameters are kept, with a
#'    loud warning.
#' @importFrom terra rast nlyr ifel as.polygons disagg
#' @importFrom sf st_as_sf st_area st_buffer st_is_empty st_union st_cast st_sf st_geometry
#' @export


do_make_water_polys <- function(site, replace = FALSE, if_needed = FALSE) {


   site <- tolower(site)
   p <- water_pars(site)
   src <- water_source(site, p)
   sig <- water_polys_signature(p, src$name)
   f <- water_polys_file(site)
   sigfile <- sub('\\.gpkg$', '_pars.txt', f)

   if(file.exists(f)) {
      old <- read_vector(f)
      labeled <- water_polys_labeled(old, p)
      same <- file.exists(sigfile) && identical(readLines(sigfile, warn = FALSE), sig)
      if(if_needed) {
         if(same) {
            message(' Water polys are up to date')
            return(invisible(FALSE))
         }
         if(labeled) {
            message('\n*****************************************************************************')
            message('***** Water polys for ', toupper(site), ' have been labeled, but were made with different')
            message('***** parameters than are now in pars.yml. Keeping the labeled polys. Run')
            message('***** make_water_polys(replace = TRUE) to rebuild them (you\'ll lose labels).')
            message('*****    was: ', if(file.exists(sigfile)) readLines(sigfile, warn = FALSE) else '(unknown)')
            message('*****    now: ', sig)
            message('*****************************************************************************\n')
            return(invisible(FALSE))
         }
      }
      else if(labeled && !replace)
         stop('Water polys for ', toupper(site), ' have been labeled. Use replace = TRUE to replace them.')
   }


   message(' Making water polys from ', src$name, if(!is.null(p$band)) paste0(' band ', p$band),
           ', water ', if(p$lessthan) '<' else '>', ' ', p$threshold)

   r <- rast(src$file)
   if(nlyr(r) > 1) {
      if(is.null(p$band))
         stop('Source ', src$name, ' has ', nlyr(r), ' bands; supply band in make_water parameters')
      if(p$band < 1 || p$band > nlyr(r))
         stop('band = ', p$band, ', but source ', src$name, ' has ', nlyr(r), ' bands')
      r <- r[[p$band]]
   }
   else if(!is.null(p$band) && p$band != 1)
      stop('band = ', p$band, ', but source ', src$name, ' has only one band')

   m <- if(p$lessthan) r < p$threshold else r > p$threshold
   m <- ifel(m, 1, NA)                                                        # water = 1, everything else NA

   x <- st_as_sf(disagg(as.polygons(m, dissolve = TRUE)))                     # polygonize and explode
   if(nrow(x) == 0)
      stop('No water found in ', src$name, ' with threshold ', p$threshold)
   x <- suppressWarnings(st_cast(x, 'POLYGON'))
   st_geometry(x) <- fill_holes(st_geometry(x), p$hole_mmu)                   # fill small holes (e.g., glint in pools)
   x <- x[as.numeric(st_area(x)) >= p$mmu, ]                                  # minimum mapping unit
   n_raw <- nrow(x)

   if(p$trim > 0) {                                                           # inward buffer
      x <- st_buffer(x, -p$trim)
      x <- x[!st_is_empty(x), ]
   }
   g <- st_union(st_geometry(x))                                              # dissolve and explode
   g <- suppressWarnings(st_cast(st_cast(g, 'MULTIPOLYGON'), 'POLYGON'))
   g <- g[as.numeric(st_area(g)) >= p$mmu]                                    # enforce MMU again after trimming
   if(length(g) == 0)
      stop('No water polys left after trimming and MMU')

   x <- st_sf(id = seq_along(g), subclass = p$subclass,
              area_m2 = round(as.numeric(st_area(g)), 2), geom = g)

   write_vector(x, f)
   writeLines(sig, sigfile)
   message('   ', nrow(x), ' water polys (', n_raw, ' before trimming), ',
           round(sum(x$area_m2)), ' m^2, written to ', basename(f))
   invisible(TRUE)
}



#' Fill holes in polygons smaller than a minimum area
#'
#' @param g `sfc` of POLYGONs
#' @param min_area Holes smaller than this (in m^2) are filled; 0 or NULL to fill none
#' @returns `sfc` with small holes removed
#' @importFrom sf st_sfc st_polygon st_crs
#' @keywords internal


fill_holes <- function(g, min_area) {


   if(is.null(min_area) || min_area <= 0)
      return(g)
   ring_area <- function(r) {                                                 # shoelace formula
      n <- nrow(r)
      abs(sum(r[-n, 1] * r[-1, 2] - r[-1, 1] * r[-n, 2])) / 2
   }
   nfilled <- 0
   g2 <- lapply(g, function(pg) {
      if(length(pg) <= 1)
         return(pg)
      small <- vapply(pg[-1], ring_area, numeric(1)) < min_area
      nfilled <<- nfilled + sum(small)
      if(!any(small)) pg else st_polygon(c(pg[1], pg[-1][!small]))
   })
   message('   filled ', nfilled, ' holes smaller than ', min_area, ' m^2')
   st_sfc(g2, crs = st_crs(g))
}
