#' Make synthetic water plots and merge them into field transects
#'
#' Second step in replacing field water samples with synthetic ones (see [make_water_polys()]).
#' Scatters circular plots in the water polys in `<SITE>_water_polys.gpkg`, and merges them into
#' `<SITE>_transects.gpkg`, replacing any synthetic water plots from a previous run.
#'
#' - Field polys with subclasses in `drop` are dropped from the transects (e.g., `20:27` to drop
#'   all field water).
#' - For each water subclass in the water polys, up to `nplots` plots are placed using a grid of
#'   `cell` m cells laid over the water. Cells that contain any water are visited in random
#'   order, and a random point in the water in each cell becomes a candidate plot center. This
#'   spreads plots in proportion to the landscape area with water rather than the amount of water,
#'   so small ditches and pools aren't swamped by big creeks, pools, and open water.
#' - Candidates closer than `spacing` m to an existing plot are skipped, as are candidates whose
#'   plots overlap any remaining field poly; the numbers skipped are reported.
#' - Plots are circles of radius `plot_radius`, clipped to the water poly, so plots at the water's
#'   edge won't be round.
#' - Plots get `source = 'water plots'` (field polys get `source = 'field'`), `year` from the
#'   `year` parameter or, if that's null, the year of the source flight, new unique `poly` ids,
#'   and `bypoly` folds. Existing field polys keep their `poly` ids and folds.
#'
#' Placement uses `seed`, so results are repeatable. Parameters are in the `make_water` block in
#' `pars.yml`, nested by site; see [water_pars()]. Parameters used here are `plot_radius`,
#' `nplots`, `spacing`, `cell`, `drop`, `year`, and `seed` (plus `source` if `year` is null).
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
#' @importFrom sf st_crs st_transform st_union st_geometry st_sample st_buffer st_intersection st_crop st_bbox
#'    st_make_grid st_intersects st_collection_extract st_cast st_sf st_distance st_coordinates st_area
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
      t0 <- Sys.time()
      ws <- w$subclass == sc
      message(' Making water plots for subclass ', sc, ' (', sum(ws), ' water polys, ',
              round(sum(as.numeric(st_area(w[ws, ])))), ' m^2)...')
      g <- st_geometry(w)[ws]

      grid <- st_make_grid(g, cellsize = p$cell, square = TRUE)               # grid over the water
      inwater <- st_intersects(grid, g)                                       # water polys in each cell
      cells <- which(lengths(inwater) > 0)
      cells <- cells[base::sample.int(length(cells))]                         # cells with water, in random order
      message('   ', length(cells), ' of ', length(grid), ' ', p$cell, ' m grid cells contain water')

      xy <- matrix(numeric(0), ncol = 2)
      got <- list()
      n_tried <- n_spacing <- n_conflict <- 0
      hit <- NULL
      for(cell in cells) {                                                    # for each cell, until we have enough plots,
         if(length(got) >= p$nplots)
            break
         n_tried <- n_tried + 1
         polys <- inwater[[cell]]
         wc <- suppressWarnings(st_crop(g[polys], st_bbox(grid[cell])))       #    water in this cell
         wc <- wc[as.numeric(st_area(wc)) > 0]
         if(length(wc) == 0)
            next
         pt <- st_sample(st_union(wc), 1, exact = TRUE)                       #    random point in water in this cell
         if(length(pt) == 0)
            next
         pxy <- st_coordinates(pt)[1, 1:2]
         if(nrow(xy) > 0 && any((xy[, 1] - pxy[1])^2 + (xy[, 2] - pxy[2])^2 < p$spacing^2)) {
            n_spacing <- n_spacing + 1                                        #    too close to an existing plot
            next
         }
         j <- polys[lengths(st_intersects(g[polys], pt)) > 0][1]               #    water poly containing the point
         if(is.na(j))
            next
         plot <- clip_plot(pt, g[j], p$plot_radius)                           #    circle clipped to that poly
         if(is.null(plot))
            next
         if(lengths(st_intersects(plot, field)) > 0) {                        #    skip if it overlaps field polys
            n_conflict <- n_conflict + 1
            hit <- c(hit, shp$subclass[st_intersects(plot, shp)[[1]]])
            next
         }
         xy <- rbind(xy, pxy)
         got[[length(got) + 1]] <- plot
      }

      message('   tried ', n_tried, ' cells; ', n_spacing, ' too close to another plot, ', n_conflict,
              ' overlapped field polys', if(n_conflict > 0) paste0(' (subclass ', paste(sort(unique(hit)), collapse = ', '), ')'))
      if(length(got) < p$nplots)
         message('   *** subclass ', sc, ': only room for ', length(got), ' of ', p$nplots,
                 ' plots with spacing of ', p$spacing, ' m')
      if(length(got) == 0)
         next

      cs <- st_sf(subclass = rep(sc, length(got)), geom = do.call(c, got))
      message('   placed ', nrow(cs), ' plots (', round(as.numeric(difftime(Sys.time(), t0, units = 'mins')), 1), ' min)')
      plots <- rbind(plots, cs)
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



#' Make a circular plot clipped to a water poly
#'
#' Keeps only the piece of the clipped circle that contains the center.
#'
#' @param pt `sfc` with one point (plot center)
#' @param poly `sfc` with one water poly containing `pt`
#' @param radius Plot radius (m)
#' @returns `sfc` with one POLYGON, or NULL if clipping fails
#' @importFrom sf st_buffer st_crop st_bbox st_intersection st_collection_extract st_cast
#'    st_intersects
#' @keywords internal


clip_plot <- function(pt, poly, radius) {


   circ <- st_buffer(pt, radius)
   x <- suppressWarnings(st_intersection(circ, st_crop(poly, st_bbox(circ))))
   x <- suppressWarnings(st_collection_extract(x, 'POLYGON'))
   x <- suppressWarnings(st_cast(st_cast(x, 'MULTIPOLYGON'), 'POLYGON'))     # explode, and
   i <- which(lengths(st_intersects(x, pt)) > 0)                              #    keep piece containing center
   if(length(i) == 0)
      return(NULL)
   x[i[1]]
}
