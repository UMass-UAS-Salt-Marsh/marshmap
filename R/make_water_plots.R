#' Make synthetic water plots and merge them into field transects
#'
#' Second step in replacing field water samples with synthetic ones (see [make_water_polys()]).
#' Scatters circular plots in the water polys in `<SITE>_water_polys.gpkg`, and merges them into
#' `<SITE>_transects.gpkg`, replacing any synthetic water plots from a previous run.
#'
#' - Field polys with subclasses in `drop` are dropped from the transects (e.g., `20:27` to drop
#'   all field water).
#' - For each water subclass in the water polys, up to `nplots` plot centers are placed at random
#'   with at least `spacing` m between them. Plots are circles of radius `plot_radius`, clipped to
#'   the water polys, so plots at the water's edge won't be round.
#' - Candidate plots that overlap any remaining field poly are excluded, and the number excluded
#'   is reported.
#' - Plots get `source = 'water plots'` (field polys get `source = 'field'`), `year` from the
#'   `year` parameter or, if that's null, the year of the source flight, new unique `poly` ids,
#'   and `bypoly` folds. Existing field polys keep their `poly` ids and folds.
#'
#' Placement uses `seed`, so results are repeatable. Parameters are in the `make_water` block in
#' `pars.yml`, nested by site; see [water_pars()]. Parameters used here are `plot_radius`,
#' `nplots`, `spacing`, `drop`, `year`, and `seed` (plus `source` if `year` is null).
#'
#' This runs after `gather`, which writes the transects. `gather(make_water = TRUE)` runs both
#' steps.
#'
#' @param site One or more site names, using 3 letter abbreviation
#' @param resources Slurm launch resources. See \link[slurmcollie]{launch}. These take priority
#'    over the function's defaults.
#' @param local If TRUE, run locally; otherwise, spawn a batch run on Unity
#' @param trap If TRUE, trap errors in local mode; if FALSE, use normal R error handling. Use this
#'   for debugging. Has no effect if local = FALSE.
#' @param comment Optional slurmcollie comment
#' @importFrom slurmcollie launch get_resources
#' @export


make_water_plots <- function(site, resources = NULL, local = FALSE, trap = TRUE, comment = NULL) {


   site <- get_sites(site)$site

   resources <- get_resources(resources, list(
      ncpus = 1,
      memory = 16,
      walltime = '01:00:00'
   ))

   if(is.null(comment))
      comment <- paste0('make_water_plots ', paste(site, collapse = ', '))

   launch('do_make_water_plots', reps = site, repname = 'site',
          local = local, trap = trap, resources = resources, comment = comment)
}



#' Make synthetic water plots for a site
#'
#' Worker for [make_water_plots()]; also called by [do_gather()] when `make_water = TRUE`.
#'
#' @param site Site abbreviation
#' @importFrom sf st_crs st_transform st_union st_geometry st_sample st_buffer st_intersection
#'    st_intersects st_collection_extract st_cast st_sf st_distance st_coordinates st_area
#' @export


do_make_water_plots <- function(site) {


   site <- tolower(site)
   p <- water_pars(site)

   tfile <- file.path(resolve_dir(the$shapefilesdir, site), paste0(toupper(site), '_transects.gpkg'))
   if(!file.exists(tfile))
      stop('Transects ', tfile, ' not found. Run gather first.')
   wfile <- water_polys_file(site)
   if(!file.exists(wfile))
      stop('Water polys ', wfile, ' not found. Run make_water_polys first.')

   shp <- read_vector(tfile)
   w <- read_vector(wfile)
   gc <- attr(shp, 'sf_column')
   if(st_crs(w) != st_crs(shp))
      w <- st_transform(w, st_crs(shp))

   year <- if(is.null(p$year)) water_source(site, p)$year else p$year


   # ---- Drop previous synthetic plots and field polys in drop subclasses ----
   if(is.null(shp$source))
      shp$source <- 'field'
   shp$source[is.na(shp$source)] <- 'field'
   old <- shp$source == 'water plots'
   if(any(old))
      message(' Replacing ', sum(old), ' existing water plots')
   shp <- shp[!old, ]

   if(!is.null(p$drop)) {
      d <- shp$subclass %in% p$drop
      if(any(d)) {
         n <- table(shp$subclass[d])
         message(' Dropping ', sum(d), ' field polys: ',
                 paste0('subclass ', names(n), ' (', n, ')', collapse = ', '))
      }
      shp <- shp[!d, ]
   }
   field <- st_union(st_geometry(shp))                                        # remaining field polys, for conflicts


   # ---- Place plots for each water subclass ----
   set.seed(p$seed)
   plots <- NULL
   for(sc in sort(unique(w$subclass))) {
      area <- st_union(st_geometry(w)[w$subclass == sc])
      ncand <- max(2000, 20 * p$nplots)
      pts <- st_sample(area, size = ncand)                                    # random candidate centers

      circ <- st_buffer(pts, p$plot_radius)
      clip <- st_intersection(circ, area)                                     # clip plots to water
      ix <- attr(clip, 'idx')[, 1]
      cs <- st_sf(id = ix, geom = clip)
      cs <- suppressWarnings(st_collection_extract(cs, 'POLYGON'))
      cs <- suppressWarnings(st_cast(st_cast(cs, 'MULTIPOLYGON'), 'POLYGON')) # explode, and
      cs <- cs[as.numeric(st_distance(cs, pts[cs$id], by_element = TRUE)) == 0, ] #    keep piece containing center
      cs <- cs[!duplicated(cs$id), ]
      cs <- cs[order(cs$id), ]

      conflict <- lengths(st_intersects(cs, field)) > 0                       # exclude plots that overlap field polys
      if(any(conflict)) {
         hit <- sort(unique(shp$subclass[unique(unlist(st_intersects(cs[conflict, ], shp)))]))
         message('   subclass ', sc, ': ', sum(conflict), ' of ', nrow(cs), ' candidate plots (',
                 round(100 * mean(conflict), 1), '%) overlap field polys (subclass ',
                 paste(hit, collapse = ', '), ') and are excluded')
      }
      cs <- cs[!conflict, ]

      xy <- st_coordinates(pts[cs$id])                                        # minimum spacing, greedy in random order
      keep <- integer(0)
      for(i in seq_len(nrow(cs))) {
         if(length(keep) == 0 ||
            all((xy[keep, 1] - xy[i, 1])^2 + (xy[keep, 2] - xy[i, 2])^2 >= p$spacing^2))
            keep <- c(keep, i)
         if(length(keep) >= p$nplots)
            break
      }
      if(length(keep) < p$nplots)
         message('   *** subclass ', sc, ': only room for ', length(keep), ' of ', p$nplots,
                 ' plots with spacing of ', p$spacing, ' m')

      cs <- cs[keep, ]
      cs$subclass <- sc
      plots <- rbind(plots, cs[, 'subclass'])
   }


   # ---- Merge into transects ----
   df <- data.frame(site = toupper(site), year = year, subclass = plots$subclass,
                    source = 'water plots')
   df[[gc]] <- st_geometry(plots)
   new <- st_sf(df, sf_column_name = gc)

   new$poly <- max(c(shp$poly, 0), na.rm = TRUE) + seq_len(nrow(new))        # new unique poly ids
   for(j in 1:5)                                                              # and folds
      new[[paste0('bypoly', sprintf('%02d', j))]] <- shuffle_folds(new$subclass)

   for(n in setdiff(names(shp), names(new)))                                  # fill in other field columns with NA
      new[[n]] <- NA
   new <- new[, names(shp)]
   shp <- rbind(shp, new)

   write_vector(shp, tfile)

   n <- table(new$subclass)
   message(' ', nrow(new), ' water plots (', paste0('subclass ', names(n), ': ', n, collapse = ', '),
           '), ', round(sum(as.numeric(st_area(new)))), ' m^2, year ', year,
           ', added to ', basename(tfile))
   invisible(new)
}
