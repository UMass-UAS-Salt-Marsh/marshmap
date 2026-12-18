#' Override a map with rule-based classes
#'
#' Applies simple rules to a map from [map()], for classes the model can't predict, such as
#' upland (from a DEM) or bare ground (from NDVI). Each rule is an R expression over the
#' model's predicted class (`class`) and named layers from the site's flights directory; where
#' it's TRUE, the pixel gets the rule's class. Rules are applied in order and the first match
#' wins. Rules only change pixels the model mapped (they don't fill holes in the map).
#'
#' The result is written as a new geoTIFF (by default `<map>_rules.tif`) with a color table and
#' class table from `classes.txt`, so [pretty_map()] shows the rule classes in its legend. A
#' text file next to it (`<map>_rules.txt`) records the rules and layers, and how many pixels
#' each rule changed, by predicted class.
#'
#' Rule-based classes have no field validation. Model accuracy statistics (CCR, Kappa, F1) apply
#' only to the model's classes, outside the areas the rules override.
#'
#' @param map A map id from the maps database, or the path to a map geoTIFF (see [pretty_map()])
#' @param rules Named character vector of rules. Names are class codes in `classes.txt` (in the
#'    same column as the map's classes, e.g., `ICS_V5`); values are R expressions using `class`
#'    and the names of `layers`, e.g.,
#'    `c('107' = 'dem > 2.75 & class != 101', '106' = 'ndvi < 0.15 & class != 101 & dem > 1.2')`.
#'    Photogrammetric DEMs are unreliable over water (spikes of several meters), so exclude
#'    water from elevation rules.
#' @param layers Named character vector of layers used in the rules, e.g.,
#'    `c(dem = '06Oct21_ESS_Low_Mica_DEM', ndvi = '17Jun22_ESS_Mid_Mica_Ortho__NDVI')`. Files are
#'    looked for in the site's flights directory (`.tif` optional), or give full paths. Layers
#'    that don't line up with the map are resampled to it (bilinear).
#' @param site Three-letter site code. Usually found from the maps database or file name.
#' @param classes Column of `classes.txt` for class names and colors. Default: as in [pretty_map()].
#' @param file Output geoTIFF. Default is `<map>_rules.tif` next to the map.
#' @param overwrite If TRUE, overwrite an existing output file
#' @returns Invisibly, a data frame of pixels changed: `rule`, `from` (predicted class), `to`
#'    (rule class), `pixels`, `percent` (of mapped pixels)
#' @importFrom rasterPrep addColorTable makeNiceTif addVat
#' @export


map_rules <- function(map, rules, layers, site = NULL, classes = NULL, file = NULL, overwrite = FALSE) {


   m <- pretty_map_find(map, site)
   r <- terra::rast(m$tif)
   message('Applying ', length(rules), ' rule', ifelse(length(rules) == 1, '', 's'), ' to ', m$tif)

   if(is.null(file))
      file <- sub('\\.tif$', '_rules.tif', m$tif, ignore.case = TRUE)
   if(file.exists(file) && !overwrite)
      stop('Output ', file, ' exists. Use overwrite = TRUE to replace it.')


   # ----- Rules -----
   if(is.null(names(rules)) || any(names(rules) == '') || any(is.na(suppressWarnings(as.integer(names(rules))))))
      stop('rules must be named by class code, e.g., c(\'107\' = \'dem > 2.75\')')
   if(is.null(names(layers)) || any(names(layers) == ''))
      stop('layers must be named, e.g., c(dem = \'06Oct21_ESS_Low_Mica_DEM\')')
   if('class' %in% names(layers))
      stop('Don\'t name a layer "class"; that\'s the model\'s predicted class')
   codes <- as.integer(names(rules))
   exprs <- lapply(rules, str2lang)
   for(k in seq_along(exprs)) {
      bad <- setdiff(all.vars(exprs[[k]]), c('class', names(layers)))
      if(length(bad) > 0)
         stop('Rule for class ', codes[k], ' (', rules[k], ') uses ', paste(bad, collapse = ', '),
              ', which isn\'t class or a layer name')
   }


   # ----- Classes: model's, plus rule classes, from classes.txt -----
   ct <- pretty_map_classes(r, classes, m$fitid)
   column <- attr(ct, 'column')
   if(is.null(column))
      stop('Can\'t tell which column of classes.txt this map uses; please supply classes')
   tbl <- read_pars_table('classes')
   i <- match(codes, tbl[[column]])
   if(any(is.na(i)))
      stop('Rule class', ifelse(sum(is.na(i)) == 1, ' ', 'es '), paste(codes[is.na(i)], collapse = ', '),
           ' not in column ', column, ' of classes.txt. Add ', ifelse(sum(is.na(i)) == 1, 'it', 'them'),
           ' (with ', column, '_name and ', column, '_color) first.')
   ct <- unique(rbind(ct[, c('value', 'name', 'color')],
                      data.frame(value = codes, name = trimws(tbl[[paste0(column, '_name')]][i]),
                                 color = trimws(tbl[[paste0(column, '_color')]][i]))))
   ct <- ct[!duplicated(ct$value), ]


   # ----- Layers -----
   fdirs <- c(resolve_dir(the$flightsdir, m$site), file.path(dirname(dirname(m$tif)), 'flights'))
   lyr <- list()
   for(nm in names(layers)) {
      f <- layers[[nm]]
      if(!grepl('\\.tif$', f, ignore.case = TRUE))
         f <- paste0(f, '.tif')
      if(!file.exists(f)) {
         g <- file.path(fdirs, f)
         g <- g[file.exists(g)]
         if(length(g) == 0)
            stop('Layer ', nm, ' (', layers[[nm]], ') not found in ', paste(unique(fdirs), collapse = ' or '))
         f <- g[1]
      }
      x <- terra::rast(f)[[1]]
      if(!terra::compareGeom(r, x, stopOnError = FALSE, messages = FALSE)) {
         message('   Resampling ', basename(f), ' to the map grid')
         x <- terra::resample(x, r, method = 'bilinear')
      }
      names(x) <- nm
      lyr[[nm]] <- x
      layers[[nm]] <- f
   }


   # ----- Apply rules -----
   rc <- r
   levels(rc) <- NULL                                                              # work with raw class codes
   names(rc) <- 'class'
   stack <- c(rc, terra::rast(lyr))

   apply_rules <- function(...) {
      a <- list(...)
      out <- a$class
      done <- is.na(out)                                                           # rules don't fill holes in the map
      for(k in seq_along(exprs)) {
         hit <- eval(exprs[[k]], a)
         hit <- !is.na(hit) & hit & !done
         out[hit] <- codes[k]
         done <- done | hit
      }
      out
   }

   f0 <- file.path(dirname(file), paste0('zz_', sub('\\.tif$', '', basename(file)), '_0.tif'))
   dtype <- if(max(c(ct$value, codes)) > 255) 'INT2U' else 'INT1U'
   out <- terra::lapp(stack, apply_rules, usenames = TRUE, filename = f0, overwrite = TRUE,
                      wopt = list(datatype = dtype, names = 'class'))


   # ----- What changed -----
   x <- terra::crosstab(c(rc, out), useNA = FALSE, long = TRUE)
   names(x) <- c('from', 'to', 'pixels')
   total <- sum(x$pixels)
   changes <- x[x$from != x$to, ]
   changes$rule <- rules[match(changes$to, codes)]
   changes$percent <- round(100 * changes$pixels / total, 3)
   changes <- changes[order(match(changes$to, codes), -changes$pixels), c('rule', 'from', 'to', 'pixels', 'percent')]
   rownames(changes) <- NULL


   # ----- Write with color table and VAT -----
   present <- sort(unique(c(x$to)))
   vat <- ct[ct$value %in% present, ]
   vat <- vat[order(vat$value), ]
   vat2 <- data.frame(value = vat$value, color = vat$color, category = paste0('[', vat$value, '] ', vat$name))
   vrt <- addColorTable(f0, table = vat2)
   makeNiceTif(source = vrt, destination = file, overwrite = TRUE, overviewResample = 'nearest', stats = FALSE, vat = TRUE)
   addVat(file, attributes = data.frame(value = vat$value, subclass = vat$value, name = vat$name, color = vat$color))
   unlink(Sys.glob(sub('\\.tif$', '.*', f0)))                                   # temp file, its .vrt, and sidecars


   # ----- Record -----
   nm <- function(v) paste0(v, ' (', ct$name[match(v, ct$value)], ')')
   txt <- c(paste0('Rule-based overrides for ', m$tif),
            paste0('Written ', format(Sys.time(), '%Y-%m-%d %H:%M'), ' to ', file),
            paste0('Classes from column ', column, ' of classes.txt'),
            '', 'Layers:', paste0('   ', names(layers), ' = ', unlist(layers)),
            '', 'Rules (applied in order; first match wins; only where the model mapped a class):',
            paste0('   ', nm(codes), ': ', rules),
            '', paste0('Pixels changed (of ', format(total, big.mark = ','), ' mapped):'),
            if(nrow(changes) == 0) '   none' else
               paste0('   ', formatC(nm(changes$to), width = -max(nchar(nm(changes$to)))), '  from ',
                      formatC(nm(changes$from), width = -max(nchar(nm(changes$from)))),
                      formatC(format(changes$pixels, big.mark = ','), width = 14), ' px',
                      formatC(sprintf('%.3f%%', changes$percent), width = 10)),
            '', 'Rule-based classes have no field validation; model accuracy statistics apply only to the model\'s classes.')
   writeLines(txt, sub('\\.tif$', '.txt', file, ignore.case = TRUE))
   message(paste(txt[-(1:2)], collapse = '\n'))
   message('Written to ', file)

   invisible(changes)
}
