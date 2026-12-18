#' Make a nice PNG map from a map result
#'
#' Takes a geoTIFF from [map()] and makes a PNG suitable for reports or static web pages:
#' the predicted classes over a simple basemap, with the site footprint, a legend, a north
#' arrow, a scale bar in meters, and an inset showing the site on the coast of Massachusetts.
#' You can also make one when mapping, with `map(..., pretty_map = TRUE)`.
#'
#' Class colors and names come from `pars/classes.txt` (not the colors stored in the geoTIFF),
#' so you can change them there. The class column (e.g., `subclass` or `ICS_V5`) is the one the
#' fit used (`reclass`), found from the fit's summary in the models directory; if that can't be
#' found, it's the column in `classes.txt` that best matches the class names in the geoTIFF.
#' If no column includes all of the map's classes, the geoTIFF's own colors and names are used.
#'
#' The basemap is Stadia Maps' Stamen Toner Lite by default. This requires a Stadia API key,
#' set as `stadia_key: <key>` in `~/marshmap.yml`. Without a key, Esri World Gray Canvas is used
#' instead. Any provider known to [maptiles::get_tiles()] may be used. Tiles are cached in
#' `<cachedir>/tiles`.
#'
#' The legend, inset, and scale bar/north arrow are each placed in the corner that overlaps
#' the site footprint least (legend first, then inset, then scale bar), unless you say where
#' they go.
#'
#' @param map A map id from the maps database, or the path to a map geoTIFF. A bare file name
#'    is looked for in the site's maps directory.
#' @param site Three-letter site code. Usually found from the maps database or the file name.
#' @param file Output PNG path. Default is the geoTIFF path with `.png`.
#' @param size Width of the map in inches (height follows the site's shape, up to 9 inches), or
#'    `c(width, height)`. Default is page width, 6.5 inches.
#' @param dpi Resolution, pixels per inch. Default 600 is beautiful for printing, PDFs, and zooming
#'    in; use ~100 for small web images. The classes are drawn at the full resolution of the PNG
#'    (each PNG pixel is the nearest pixel of the map geoTIFF), so higher `dpi` shows more detail.
#' @param classes Column of `classes.txt` to use for class colors and names, e.g., `ICS_V5`.
#'    Default: the fit's `reclass`, or the best match (see Details).
#' @param legend Legend position: `auto`, or a corner, e.g., `bottom left`
#' @param inset Inset map position: `auto`, a corner, or FALSE for no inset
#' @param scalebar Scale bar and north arrow position: `auto`, a corner, or FALSE for neither
#' @param basemap Basemap tile provider (see [maptiles::get_tiles()]), or NULL for none
#' @param inset_basemap Tile provider for the inset map
#' @param inset_extent Extent of the inset map, `c(lon_min, lon_max, lat_min, lat_max)`. The
#'    default covers coastal Massachusetts.
#' @param erase Erase bad areas (such as beaches and surf) from the map. TRUE (default) erases
#'    the polygons in `erase.gpkg` (or `erase.shp`) in the site's shapefiles directory, if there
#'    is one; FALSE doesn't erase; or give the path to a shapefile or GeoPackage. Use this to
#'    erase maps made before the erase file existed; maps made since then by [map()] are
#'    already erased.
#' @param footprint Path to a footprint shapefile or GeoPackage. Default is
#'    `<SITE>_footprint.gpkg` (or `.shp`) in the site's shapefiles directory. Use FALSE for none.
#' @param footprint_color Color of the footprint outline
#' @param footprint_lwd Width of the footprint outline
#' @param buffer Space around the footprint, as a proportion of its larger dimension
#' @param title Title above the map: TRUE for the site name (`site_name` in `sites.txt`), a
#'    character string, or FALSE for none
#' @param subtitle Smaller line under the title: TRUE for the model number (e.g., "model 1701")
#'    when the fit is known, a character string, or FALSE for none
#' @param pointsize Base text size, points
#' @param antialias Smooths class edges: each PNG pixel blends the colors of an `antialias` x
#'    `antialias` grid of map pixels within it. Use 1 for hard-edged pixels (one map pixel per
#'    PNG pixel).
#' @returns Invisibly, the path to the PNG
#' @importFrom terra rast crop ext crs cats coltab as.array nlyr readStart readStop readValues rowFromY colFromX
#' @importFrom sf st_read st_transform st_union st_bbox st_as_sfc st_centroid st_coordinates
#'    st_intersection st_area st_geometry st_sfc st_polygon st_crs st_buffer st_zm st_make_valid
#' @importFrom grDevices rgb as.raster adjustcolor dev.off png col2rgb
#' @importFrom graphics par plot.new plot.window rect text polygon rasterImage box strwidth strheight segments points
#' @export


pretty_map <- function(map, site = NULL, file = NULL, size = 6.5, dpi = 600, classes = NULL,
                       legend = 'auto', inset = 'auto', scalebar = 'auto',
                       basemap = 'Stadia.StamenTonerLite', inset_basemap = 'Esri.WorldGrayCanvas',
                       inset_extent = c(-71.5, -69.85, 41.2, 42.9),
                       erase = TRUE, footprint = NULL, footprint_color = '#404040', footprint_lwd = 4,
                       buffer = 0.05, title = TRUE, subtitle = TRUE, pointsize = 9,
                       antialias = 3) {


   # ----- Find the map, site, and fit -----
   m <- pretty_map_find(map, site)
   r <- terra::rast(m$tif)
   message('Making pretty map of ', m$tif)


   # ----- Classes: colors and names -----
   ct <- pretty_map_classes(r, classes, m$fitid)


   # ----- Footprint and extent -----
   fp <- pretty_map_footprint(footprint, m$site, m$tif, r)
   bb <- if(is.null(fp)) as.vector(terra::ext(r)) else {b <- sf::st_bbox(fp); c(b['xmin'], b['xmax'], b['ymin'], b['ymax'])}
   bb <- unname(bb)
   pad <- buffer * max(bb[2] - bb[1], bb[4] - bb[3])
   xlim <- c(bb[1] - pad, bb[2] + pad)
   ylim <- c(bb[3] - pad, bb[4] + pad)
   dx <- diff(xlim)
   dy <- diff(ylim)

   if(length(size) == 1) {                                                         # width given: height from site shape
      w <- size
      h <- w * dy / dx
      if(h > 9) {                                                                  #    but no taller than 9 inches
         h <- 9
         w <- h * dx / dy
      }
   }
   else {                                                                          # width and height given: expand extent to fit
      w <- size[1]
      h <- size[2]
      if(dy / dx < h / w) {
         e <- (dx * h / w - dy) / 2
         ylim <- ylim + c(-e, e)
      }
      else {
         e <- (dy * w / h - dx) / 2
         xlim <- xlim + c(-e, e)
      }
      dx <- diff(xlim)
      dy <- diff(ylim)
   }
   upi <- dx / w                                                                   # map units per inch


   # ----- Title and subtitle, in a band above the map -----
   if(isTRUE(title)) {
      sites <- tryCatch(read_pars_table('sites'), error = function(e) NULL)
      title <- if(!is.null(sites) && !is.na(i <- match(m$site, tolower(sites$site))) && nzchar(sites$site_name[i]))
         trimws(sites$site_name[i]) else toupper(m$site)
   }
   if(isTRUE(subtitle))
      subtitle <- if(!is.null(m$fitid)) paste('model', m$fitid) else FALSE
   title <- if(isFALSE(title) || is.null(title)) NULL else as.character(title)
   subtitle <- if(isFALSE(subtitle) || is.null(subtitle)) NULL else as.character(subtitle)
   band <- 0.12 + (!is.null(title)) * 0.3 + (!is.null(subtitle)) * 0.2           # band height, inches
   if(is.null(title) && is.null(subtitle))
      band <- 0


   # ----- Open device -----
   if(is.null(file))
      file <- sub('\\.tif$', '.png', m$tif, ignore.case = TRUE)
   if(requireNamespace('ragg', quietly = TRUE))
      ragg::agg_png(file, width = w, height = h + band, units = 'in', res = dpi, pointsize = pointsize, background = 'white')
   else
      png(file, width = w, height = h + band, units = 'in', res = dpi, pointsize = pointsize, type = 'cairo', bg = 'white')
   on.exit(dev.off(), add = TRUE)

   par(mar = c(0, 0, 0, 0), oma = c(0, 0, 0, 0), xaxs = 'i', yaxs = 'i')
   plot.new()
   par(plt = c(0, 1, 0, h / (h + band)))                                           # map below the title band
   plot.window(xlim, ylim, asp = 1)
   frame <- sf::st_as_sfc(sf::st_bbox(c(xmin = xlim[1], xmax = xlim[2], ymin = ylim[1], ymax = ylim[2]), crs = sf::st_crs(terra::crs(r))))


   # ----- Basemap -----
   if(!is.null(basemap)) {
      tiles <- pretty_map_tiles(frame, basemap, res = upi / dpi)
      if(!is.null(tiles))
         pretty_map_draw_rgb(tiles)
   }


   # ----- Classes -----
   img <- pretty_map_render(r, ct, xlim, ylim, ncol = round(w * dpi), nrow = round(h * dpi), k = antialias)
   if(!is.null(ev <- get_erase(erase, m$site, terra::crs(r)))) {                  # erase bad areas, at PNG resolution
      g <- terra::rast(nrows = nrow(img), ncols = ncol(img), xmin = xlim[1], xmax = xlim[2],
                       ymin = ylim[1], ymax = ylim[2], crs = terra::crs(r))
      img[terra::as.matrix(terra::rasterize(ev, g, background = 0), wide = TRUE) == 1] <- 'transparent'
   }
   rasterImage(as.raster(img), xlim[1], ylim[1], xlim[2], ylim[2], interpolate = FALSE)


   # ----- Footprint -----
   if(!is.null(fp))
      plot(sf::st_geometry(fp), add = TRUE, border = footprint_color, lwd = footprint_lwd, col = NA)


   # ----- Furniture: legend, inset, scale bar and north arrow -----
   ip <- 0.08 * upi                                                                # inner padding, 0.08 in
   op <- 0.12 * upi                                                                # distance from map edge
   lh <- strheight('Mg') * 1.5                                                     # legend line height
   used <- ct[ct$value %in% pretty_map_values(r), ]

   items <- list()
   items$legend <- list(where = legend,
                        w = 2 * ip + lh + 0.6 * lh + max(strwidth(used$name)),
                        h = 2 * ip + nrow(used) * lh)
   if(!isFALSE(inset)) {
      iw <- min(1.4, 0.3 * w) * upi
      win <- pretty_map_inset_window(inset_extent, terra::crs(r))
      items$inset <- list(where = inset, w = iw, h = iw * diff(win[3:4]) / diff(win[1:2]))
   }
   if(!isFALSE(scalebar)) {
      sb <- pretty_map_scale_length(0.35 * dx)
      items$scalebar <- list(where = scalebar,
                             w = 2 * ip + sb + strwidth(paste0(format(sb, big.mark = ','), ' m')) / 2 + 0.45 * upi,
                             h = 2 * ip + 0.5 * upi)
   }

   corners <- c('bottom right', 'top right', 'bottom left', 'top left')
   pref <- list(legend = corners, inset = c('top left', 'top right', 'bottom left', 'bottom right'),
                scalebar = c('bottom left', 'bottom right', 'top left', 'top right'))
   taken <- character()
   for(nm in names(items)) {
      it <- items[[nm]]
      if(identical(it$where, 'auto') || isTRUE(it$where)) {
         cand <- setdiff(pref[[nm]], taken)
         if(length(cand) == 0) cand <- pref[[nm]]
         overlap <- sapply(cand, function(cn) {
            b <- pretty_map_box(cn, it$w, it$h, xlim, ylim, op)
            if(is.null(fp)) 0 else pretty_map_overlap(b, fp, sf::st_crs(terra::crs(r)))
         })
         it$where <- cand[which.min(round(overlap, 2))]                            # ties go to preferred corner
      }
      else {
         it$where <- tolower(gsub('[-_]', ' ', it$where))
         if(!it$where %in% corners)
            stop(nm, ' position must be auto or one of ', paste(corners, collapse = ', '))
      }
      taken <- c(taken, it$where)
      it$box <- pretty_map_box(it$where, it$w, it$h, xlim, ylim, op)
      items[[nm]] <- it
   }

   panel <- function(b) rect(b[1], b[3], b[2], b[4], col = adjustcolor('white', 0.85), border = 'gray50', lwd = 0.75)

   b <- items$legend$box                                                           # legend
   panel(b)
   y <- b[4] - ip - lh / 2 - (seq_len(nrow(used)) - 1) * lh
   rect(b[1] + ip, y - lh * 0.35, b[1] + ip + lh * 0.9, y + lh * 0.35, col = used$color, border = 'gray30', lwd = 0.5)
   text(b[1] + ip + lh * 0.9 + 0.6 * lh * 0.8, y, used$name, adj = c(0, 0.5))

   if(!is.null(items$inset)) {                                                     # inset
      b <- items$inset$box
      tiles <- pretty_map_tiles(sf::st_as_sfc(sf::st_bbox(c(xmin = win[1], xmax = win[2], ymin = win[3], ymax = win[4]),
                                                  crs = sf::st_crs(terra::crs(r)))), inset_basemap, zoom = 7)
      rect(b[1], b[3], b[2], b[4], col = 'white', border = NA)
      if(!is.null(tiles))
         pretty_map_draw_rgb(tiles, into = b, from = win)
      cx <- b[1] + (mean(xlim) - win[1]) / diff(win[1:2]) * (b[2] - b[1])
      cy <- b[3] + (mean(ylim) - win[3]) / diff(win[3:4]) * (b[4] - b[3])
      points(cx, cy, pch = 22, cex = 1.4, bg = '#d7301f', col = 'white', lwd = 1)
      rect(b[1], b[3], b[2], b[4], col = NA, border = 'gray30', lwd = 0.75)
   }

   if(!is.null(items$scalebar)) {                                                  # scale bar and north arrow
      b <- items$scalebar$box
      panel(b)
      x0 <- b[1] + ip + strwidth('0') / 2
      y0 <- b[3] + ip + strheight('0') * 1.6
      bh <- 0.06 * upi
      for(k in 0:3)
         rect(x0 + k * sb / 4, y0, x0 + (k + 1) * sb / 4, y0 + bh, col = c('black', 'white')[k %% 2 + 1], border = 'black', lwd = 0.5)
      text(c(x0, x0 + sb / 2, x0 + sb), y0 - strheight('0') * 0.9,
           c('0', format(sb / 2, big.mark = ','), paste0(format(sb, big.mark = ','), ' m')), cex = 0.85)
      ax <- b[2] - ip - 0.15 * upi                                                 # north arrow (grid north)
      ay <- b[3] + ip
      ah <- 0.3 * upi
      polygon(ax + c(0, 0.09, 0, -0.09) * upi, ay + c(ah, 0, 0.08 * upi, 0), col = 'black', border = 'black')
      text(ax, ay + ah + strheight('N') * 0.7, 'N', font = 2)
   }

   box(lwd = 1, col = 'gray30')

   if(band > 0) {                                                                  # title and subtitle
      par(xpd = NA)
      y <- ylim[2] + (band - 0.1) * upi
      if(!is.null(title)) {
         y <- y - 0.24 * upi
         text(mean(xlim), y, title, cex = 1.6, font = 2, adj = c(0.5, 0))
      }
      if(!is.null(subtitle)) {
         y <- y - 0.19 * upi
         text(mean(xlim), y, subtitle, cex = 1.05, col = 'gray25', adj = c(0.5, 0))
      }
      par(xpd = FALSE)
   }

   message('Pretty map written to ', file)
   invisible(file)
}


# ----- Helpers (internal) -----

#' Find the geoTIFF, site, and fit for pretty_map
#' @param map Map id or path
#' @param site Site code or NULL
#' @returns List of `tif`, `site`, `fitid`
#' @keywords internal

pretty_map_find <- function(map, site) {


   fitid <- NULL
   tif <- NULL
   mdb <- tryCatch({load_database('mdb'); the$mdb}, error = function(e) NULL)

   if(is.numeric(map)) {
      if(is.null(mdb) || is.na(i <- match(map, mdb$mapid)))
         stop('Map id ', map, ' not found in the maps database')
      tif <- mdb$result[i]
      site <- if(is.null(site)) mdb$site[i] else site
      fitid <- mdb$fitid[i]
   }
   else {
      tif <- map
      if(!grepl('\\.tif$', tif, ignore.case = TRUE))
         tif <- paste0(tif, '.tif')
      if(!is.null(mdb) && !is.na(i <- match(sub('_rules\\.tif$', '.tif', basename(tif), ignore.case = TRUE), rev(basename(mdb$result))))) {   # latest maps database entry for this file
         i <- nrow(mdb) + 1 - i
         site <- if(is.null(site)) mdb$site[i] else site
         fitid <- mdb$fitid[i]
      }
      if(is.null(site)) {                                                          # site from file name, e.g., map_..._NOR_1701_all.tif
         s <- regmatches(basename(tif), regexpr('_[A-Z]{2,3}_', basename(tif)))
         if(length(s) == 1)
            site <- gsub('_', '', s)
      }
      if(!file.exists(tif) && dirname(tif) == '.' && !is.null(site))
         tif <- file.path(resolve_dir(the$mapsdir, tolower(site)), tif)
   }
   if(!file.exists(tif))
      stop('Map ', tif, ' not found')
   if(is.null(site))
      stop('Can\'t tell the site for ', tif, '; please supply site')

   list(tif = tif, site = tolower(site), fitid = if(length(fitid) == 1 && !is.na(fitid)) fitid else NULL)
}


#' Class values, colors, and names for pretty_map
#' @param r Map raster
#' @param classes Column of classes.txt, or NULL to find it
#' @param fitid Fit id, or NULL
#' @returns Data frame of `value`, `name`, `color`
#' @keywords internal

pretty_map_classes <- function(r, classes, fitid) {


   vat <- terra::cats(r)[[1]]                                                             # classes in the geoTIFF
   if(is.null(vat) || nrow(vat) == 0) {
      tif_tab <- NULL
      vals <- pretty_map_values(r)
      tif_tab <- data.frame(value = vals, name = as.character(vals))
   }
   else {
      tif_tab <- data.frame(value = vat[[1]], name = sub('^\\[[^]]*\\]\\s*', '', as.character(vat[[2]])))
   }
   tif_cols <- terra::coltab(r)[[1]]
   tif_tab$color <- if(!is.null(tif_cols) && nrow(tif_cols) > 0)
      rgb(as.matrix(tif_cols[match(tif_tab$value, tif_cols[[1]]), 2:4]), maxColorValue = 255) else 'gray50'

   tbl <- tryCatch(read_pars_table('classes'), error = function(e) NULL)
   if(is.null(tbl)) {
      message('Can\'t read classes.txt; using colors from the geoTIFF')
      return(tif_tab)
   }
   cand <- names(tbl)[paste0(names(tbl), '_name') %in% names(tbl) & paste0(names(tbl), '_color') %in% names(tbl)]

   if(is.null(classes) && !is.null(fitid)) {                                       # the fit's reclass, from its summary
      sf <- file.path(the$modelsdir, paste0('fit_', fitid, '_summary.txt'))
      if(file.exists(sf)) {
         l <- grep('^\\s+- reclass:', readLines(sf), value = TRUE)
         if(length(l) == 1) {
            classes <- trimws(sub('.*reclass:', '', l))
            if(classes %in% c('', 'NULL'))
               classes <- 'subclass'
            message('Using classes column ', classes, ' (reclass for fit ', fitid, ')')
         }
      }
   }
   if(is.null(classes)) {                                                          # else best match to geoTIFF names
      score <- sapply(cand, function(cl) {
         if(!all(tif_tab$value %in% tbl[[cl]]))
            return(-1)
         nm <- tbl[[paste0(cl, '_name')]][match(tif_tab$value, tbl[[cl]])]
         sum(tolower(trimws(nm)) == tolower(trimws(tif_tab$name)))
      })
      if(length(score) == 0 || max(score) < 0) {
         message('No column in classes.txt includes all of this map\'s classes; using colors from the geoTIFF')
         return(tif_tab)
      }
      classes <- cand[which.max(score)]
      message('Using classes column ', classes, ' (best match to class names in the geoTIFF)')
   }
   if(!classes %in% cand)
      stop('Column ', classes, ' (with ', classes, '_name and ', classes, '_color) not found in classes.txt')

   i <- match(tif_tab$value, tbl[[classes]])
   if(any(is.na(i)))
      stop('Classes ', paste(tif_tab$value[is.na(i)], collapse = ', '), ' are not in column ', classes, ' of classes.txt')
   out <- data.frame(value = tif_tab$value,
                     name = trimws(tbl[[paste0(classes, '_name')]][i]),
                     color = trimws(tbl[[paste0(classes, '_color')]][i]))
   attr(out, 'column') <- classes                                                  # classes.txt column used (for map_rules)
   out
}


#' Render a map raster at output resolution for pretty_map
#'
#' Each output pixel is the average color of a `k` x `k` grid of samples within it, each sample
#' taken from the nearest cell of the full-resolution raster, with transparency for the share of
#' samples that are outside the map. This anti-aliases class edges. Reads row by row from the
#' native data (not overviews), so memory use is small even for huge maps.
#'
#' @param r Map raster
#' @param ct Class table, with `value` and `color`
#' @param xlim,ylim Output extent, map units
#' @param ncol,nrow Output size, pixels
#' @param k Samples per pixel in each direction (1 = no anti-aliasing)
#' @returns Character matrix of colors, `nrow` x `ncol`
#' @keywords internal

pretty_map_render <- function(r, ct, xlim, ylim, ncol, nrow, k = 3) {


   r <- r[[1]]
   k <- max(1, round(k))
   rgbm <- t(grDevices::col2rgb(ct$color))                                       # classes x 3
   xc <- xlim[1] + (seq_len(ncol * k) - 0.5) * diff(xlim) / (ncol * k)          # sample centers
   yc <- ylim[2] - (seq_len(nrow * k) - 0.5) * diff(ylim) / (nrow * k)
   cols <- terra::colFromX(r, xc)                                                # nearest source cells
   rows <- terra::rowFromY(r, yc)
   out <- matrix('transparent', nrow, ncol)
   ok <- !is.na(cols)
   if(!any(ok) || all(is.na(rows)))
      return(out)

   c0 <- min(cols[ok])                                                           # read only the columns we need
   nc <- max(cols[ok]) - c0 + 1
   grp <- rep(rep(seq_len(ncol), each = k), each = k)                            # output column of each sample in a k-row block
   terra::readStart(r)
   on.exit(terra::readStop(r))
   last <- NA
   x <- NULL
   for(i in seq_len(nrow)) {
      smp <- matrix(NA_integer_, k, ncol * k)                                    # class index of each sample
      for(j in seq_len(k)) {
         rr <- rows[(i - 1) * k + j]
         if(is.na(rr))
            next
         if(!identical(rr, last)) {                                              # reuse the row if samples are finer than the map
            x <- terra::readValues(r, row = rr, nrows = 1, col = c0, ncols = nc)
            last <- rr
         }
         smp[j, ok] <- match(x[cols[ok] - c0 + 1], ct$value)
      }
      idx <- as.vector(smp)                                                      # column-major: k samples per sample column
      valid <- !is.na(idx)
      if(!any(valid))
         next
      s <- rowsum(rgbm[idx[valid], , drop = FALSE], grp[valid])                 # summed RGB per output pixel
      g <- as.integer(rownames(s))
      n <- tabulate(grp[valid], ncol)[g]
      out[i, g] <- grDevices::rgb(s[, 1] / n, s[, 2] / n, s[, 3] / n, alpha = 255 * n / k ^ 2, maxColorValue = 255)
   }
   out
}


#' Class values present in a map raster
#' @param r Map raster
#' @returns Vector of values
#' @keywords internal

pretty_map_values <- function(r) {


   vat <- terra::cats(r)[[1]]
   if(!is.null(vat) && nrow(vat) > 0)
      return(vat[[1]])
   u <- terra::unique(r)
   sort(unique(as.numeric(u[[1]])))
}


#' Read the site footprint for pretty_map
#' @param footprint Path, NULL to find it, or FALSE for none
#' @param site Site code
#' @param tif Path to the map geoTIFF
#' @param r Map raster
#' @returns sf footprint in the map's CRS, or NULL
#' @keywords internal

pretty_map_footprint <- function(footprint, site, tif, r) {


   if(isFALSE(footprint))
      return(NULL)
   if(is.null(footprint)) {
      dirs <- c(resolve_dir(the$shapefilesdir, site), file.path(dirname(dirname(tif)), 'shapefiles'))
      f <- as.vector(outer(dirs, paste0(toupper(site), '_footprint', c('.gpkg', '.shp')), file.path))
      f <- f[file.exists(f)]
      if(length(f) == 0) {
         message('No footprint found for site ', toupper(site), '; mapping without it')
         return(NULL)
      }
      footprint <- f[1]
   }
   fp <- sf::st_make_valid(sf::st_zm(sf::st_read(footprint, quiet = TRUE), drop = TRUE))
   sf::st_transform(sf::st_union(fp), sf::st_crs(terra::crs(r)))
}


#' Get basemap tiles for pretty_map
#' @param x sf polygon of the area, in the map's CRS
#' @param provider Tile provider
#' @param res Target resolution (map units per pixel), used to choose the zoom
#' @param zoom Zoom level; overrides `res`
#' @returns RGB SpatRaster in the map's CRS, or NULL on failure
#' @keywords internal

pretty_map_tiles <- function(x, provider, res = NULL, zoom = NULL) {


   if(!requireNamespace('maptiles', quietly = TRUE)) {
      message('Package maptiles isn\'t installed; no basemap')
      return(NULL)
   }
   apikey <- NULL
   if(grepl('^Stadia', provider)) {
      apikey <- the$stadia_key
      if(is.null(apikey) || !nzchar(apikey)) {
         message('No stadia_key in ~/marshmap.yml; using Esri.WorldGrayCanvas basemap instead of ', provider)
         provider <- 'Esri.WorldGrayCanvas'
         apikey <- NULL
      }
   }
   if(is.null(zoom)) {                                                             # zoom with tiles at least as fine as output
      lat <- sf::st_coordinates(sf::st_transform(sf::st_centroid(x), 4326))[2]
      zoom <- ceiling(log2(156543.03 * cos(lat * pi / 180) / res)) - 1             # -1 because we use retina (512 px) tiles
      zoom <- max(1, min(zoom, 18))
   }
   if(grepl('^Esri', provider))                                                    # Esri gray canvas tiles stop at zoom 16
      zoom <- min(zoom, 16)
   args <- list(x = x, provider = provider, zoom = zoom, crop = TRUE, project = TRUE, retina = TRUE,
                cachedir = file.path(the$cachedir, 'tiles'), verbose = FALSE)
   if(!is.null(apikey))
      args$apikey <- apikey
   tryCatch(do.call(maptiles::get_tiles, args),
            error = function(e) {
               warning('Couldn\'t get basemap tiles from ', provider, ': ', conditionMessage(e))
               NULL
            })
}


#' Draw an RGB raster with rasterImage
#' @param x RGB SpatRaster
#' @param into Optional box (`xmin`, `xmax`, `ymin`, `ymax`) to draw into, for the inset
#' @param from Extent of `x` that maps to `into`
#' @keywords internal

pretty_map_draw_rgb <- function(x, into = NULL, from = NULL) {


   a <- terra::as.array(x)
   a[is.na(a)] <- 255
   if(dim(a)[3] >= 4)                                                              # blend alpha with white
      for(k in 1:3) a[, , k] <- a[, , k] * a[, , 4] / 255 + 255 * (1 - a[, , 4] / 255)
   img <- as.raster(matrix(rgb(a[, , 1], a[, , 2], a[, , 3], maxColorValue = 255), nrow = dim(a)[1]))
   e <- as.vector(terra::ext(x))
   if(!is.null(into)) {                                                            # rescale from map coordinates into the box
      sx <- function(v) into[1] + (v - from[1]) / diff(from[1:2]) * (into[2] - into[1])
      sy <- function(v) into[3] + (v - from[3]) / diff(from[3:4]) * (into[4] - into[3])
      e <- c(max(sx(e[1]), into[1]), min(sx(e[2]), into[2]), max(sy(e[3]), into[3]), min(sy(e[4]), into[4]))
   }
   rasterImage(img, e[1], e[3], e[2], e[4], interpolate = TRUE)
}


#' Inset window in map coordinates
#' @param lonlat `c(lon_min, lon_max, lat_min, lat_max)`
#' @param crs Map CRS
#' @returns `c(xmin, xmax, ymin, ymax)`
#' @keywords internal

pretty_map_inset_window <- function(lonlat, crs) {


   b <- sf::st_bbox(sf::st_transform(sf::st_as_sfc(sf::st_bbox(c(xmin = lonlat[1], xmax = lonlat[2], ymin = lonlat[3], ymax = lonlat[4]),
                                                crs = sf::st_crs(4326))), sf::st_crs(crs)))
   unname(c(b['xmin'], b['xmax'], b['ymin'], b['ymax']))
}


#' A nice round scale bar length
#' @param target Approximate length, m
#' @returns Length, m (1, 2, 3, 4, 5, 6, or 8 x 10^k, no more than target)
#' @keywords internal

pretty_map_scale_length <- function(target) {


   p <- 10 ^ floor(log10(target))
   n <- c(1, 2, 3, 4, 5, 6, 8, 10) * p
   max(n[n <= target])
}


#' Box for a map element in a corner
#' @param corner e.g., `bottom left`
#' @param w,h Width and height, map units
#' @param xlim,ylim Map limits
#' @param op Offset from map edge, map units
#' @returns `c(xmin, xmax, ymin, ymax)`
#' @keywords internal

pretty_map_box <- function(corner, w, h, xlim, ylim, op) {


   x <- if(grepl('left', corner)) xlim[1] + op + c(0, w) else xlim[2] - op - c(w, 0)
   y <- if(grepl('bottom', corner)) ylim[1] + op + c(0, h) else ylim[2] - op - c(h, 0)
   c(x, y)
}


#' Proportion of a box covered by the footprint
#' @param b Box, `c(xmin, xmax, ymin, ymax)`
#' @param fp Footprint (sf)
#' @param crs CRS
#' @returns Proportion
#' @keywords internal

pretty_map_overlap <- function(b, fp, crs) {


   p <- sf::st_as_sfc(sf::st_bbox(c(xmin = b[1], xmax = b[2], ymin = b[3], ymax = b[4]), crs = crs))
   i <- suppressWarnings(sf::st_intersection(p, sf::st_geometry(fp)))
   if(length(i) == 0) 0 else as.numeric(sum(sf::st_area(i)) / sf::st_area(p))
}


#' Make a pretty map at the end of a map run, if requested
#'
#' Errors (e.g., no internet for basemap tiles on a compute node) become warnings, so they
#' don't fail the map run. You can always run [pretty_map()] afterwards.
#'
#' @param opt FALSE, TRUE, or a list of arguments to [pretty_map()]
#' @param tif Path to the map geoTIFF
#' @param site Site code
#' @param erase Passed to [pretty_map()], unless `opt` includes `erase`
#' @keywords internal

run_pretty_map <- function(opt, tif, site, erase = TRUE) {


   if(isFALSE(opt) || is.null(opt))
      return(invisible())
   args <- c(list(map = tif, site = site, erase = erase), if(is.list(opt)) opt)
   args <- args[!duplicated(names(args), fromLast = TRUE)]                       # opt's erase, if any, wins
   tryCatch(do.call(pretty_map, args),
            error = function(e) warning('pretty_map failed: ', conditionMessage(e), '. You can run pretty_map(\'', tif, '\') later.'))
   invisible()
}
