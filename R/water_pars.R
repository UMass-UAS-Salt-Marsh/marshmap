#' Get synthetic water parameters for a site
#'
#' Reads the `make_water` block in `pars.yml`, merging block-level defaults with the
#' site's entry under `sites`. Any parameter may be given at either level; site-level
#' values win. Built-in defaults are used for anything not given.
#'
#' ```
#' make_water:
#'   mmu: 1                    # minimum mapping unit (m^2)
#'   hole_mmu: 1               # fill holes in water smaller than this (m^2); 0 to fill none
#'   trim: 0.1                 # inward buffer (m)
#'   plot_radius: 1            # radius of circular plots (m)
#'   nplots: 100               # number of plots per water subclass
#'   spacing: 20               # minimum distance between plot centers in a subclass (m)
#'   cell: 20                  # grid cell size for placing plots (m); defaults to spacing
#'   subclass: 20              # subclass assigned to new water polys
#'   drop: 20:27               # drop field polys with these subclasses (omit or null to keep all)
#'   seed: 42                  # random seed for plot placement and fold assignment
#'   sites:
#'     ess:
#'       source: <file, portable, or search name of a gathered image>
#'       band: 5               # band of source (not needed for single-band images)
#'       threshold: 3000
#'       lessthan: true        # water is < threshold (true) or > threshold (false)
#'       year: null            # year for plots; null to use year of source flight
#' ```
#'
#' `drop` may be a list of subclasses, a single subclass, or a range string such as `20:27`.
#'
#' @param site Site abbreviation
#' @returns Named list of parameters
#' @keywords internal


water_pars <- function(site) {


   b <- the$make_water
   if(is.null(b))
      stop('No make_water block in pars.yml')
   s <- b$sites[[tolower(site)]]
   if(is.null(s))
      stop('No make_water parameters for site ', site, ' in pars.yml (make_water: sites: ', tolower(site), ':)')

   p <- list(lessthan = TRUE, mmu = 1, hole_mmu = 1, trim = 0.1, plot_radius = 1, nplots = 100,
             spacing = 20, subclass = 20, drop = NULL, seed = 42)             # built-in defaults
   p <- utils::modifyList(p, b[names(b) != 'sites'])                          # block-level defaults
   p <- utils::modifyList(p, s)                                               # site-level values

   if(is.null(p$source) || is.null(p$threshold))
      stop('make_water parameters for site ', site, ' must include source and threshold')
   if(!is.logical(p$lessthan) || length(p$lessthan) != 1)
      stop('make_water: lessthan must be true or false')

   if(is.null(p$cell))
      p$cell <- p$spacing
   p$drop <- parse_subclasses(p$drop)
   p
}



#' Parse a subclass list that may contain ranges such as `20:27`
#'
#' @param d NULL, numeric vector, list, or character with ranges
#' @returns Numeric vector of subclasses, or NULL
#' @keywords internal


parse_subclasses <- function(d) {


   if(is.null(d))
      return(NULL)
   d <- unlist(d)
   if(is.numeric(d))
      return(d)
   d <- trimws(unlist(strsplit(as.character(d), ',')))
   unlist(lapply(d, function(z) {
      if(grepl('^\\d+\\s*:\\s*\\d+$', z)) {
         z <- as.numeric(strsplit(z, ':')[[1]])
         seq(z[1], z[2])
      }
      else if(grepl('^\\d+$', z))
         as.numeric(z)
      else
         stop('Bad subclass specification in make_water drop: ', z)
   }))
}



#' Resolve the source image for synthetic water
#'
#' @param site Site abbreviation
#' @param p Parameters from `water_pars`
#' @returns List with `file` (full path), `name` (file name), and `year` (flight year)
#' @keywords internal


water_source <- function(site, p) {


   site <- tolower(site)
   f <- find_orthos(site, p$source, screen = FALSE)
   if(nrow(f) != 1)
      stop('make_water source "', p$source, '" matches ', nrow(f), ' images at site ', site,
           ' (must match exactly one)', if(nrow(f) > 1) paste0(': ', paste(f$file, collapse = ', ')))
   db <- get_flights_db(site)
   list(file = file.path(resolve_dir(the$flightsdir, site), f$file),
        name = f$file,
        year = as.numeric(db$year[f$row]))
}



#' Path to a site's synthetic water polys GeoPackage
#'
#' @param site Site abbreviation
#' @returns Path to `<SITE>_water_polys.gpkg` in the shapefiles directory
#' @keywords internal


water_polys_file <- function(site)
   file.path(resolve_dir(the$shapefilesdir, tolower(site)), paste0(toupper(site), '_water_polys.gpkg'))



#' Signature of the parameters that determine water polys
#'
#' Used to tell whether existing water polys were made with the current parameters.
#'
#' @param p Parameters from `water_pars`
#' @param source_name File name of resolved source image
#' @returns Character string
#' @keywords internal


water_polys_signature <- function(p, source_name) {


   k <- list(source = source_name, band = p$band, threshold = p$threshold,
             lessthan = p$lessthan, mmu = p$mmu, hole_mmu = p$hole_mmu, trim = p$trim)
   paste(names(k), sapply(k, function(v) if(is.null(v)) 'NULL' else paste(format(v), collapse = ',')),
         sep = '=', collapse = '; ')
}



#' Have water polys been labeled with subclasses?
#'
#' Polys are considered labeled if any has a subclass other than the default `subclass`.
#'
#' @param x `sf` water polys
#' @param p Parameters from `water_pars`
#' @returns TRUE if labeled
#' @keywords internal


water_polys_labeled <- function(x, p)
   any(x$subclass != p$subclass, na.rm = TRUE)
