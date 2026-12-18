#' Assemble U-Net map predictions into a georeferenced GeoTIFF
#'
#' Reads the predicted classes written by `predict_unet_map.py` (overlapping
#' patches already averaged, nodata masked), maps them back to original class
#' numbers, and writes a GeoTIFF with a color table matching the project
#' classes. Works a strip at a time, so memory use is small.
#'
#' @param patches_dir Directory with map metadata and prediction outputs
#' @param output_file Full path for the output GeoTIFF
#' @param config Config list (from prep yaml, with `classes` and `site`)
#' @param write_probs If TRUE, also write per-class probability layers as a
#'   multi-band GeoTIFF alongside the classification
#' @param erase SpatVector of polygons to erase (set to nodata), or NULL. Probability layers
#'   aren't erased.
#' @importFrom terra rast writeStart writeValues writeStop rasterize project crs readStart readStop readValues
#' @importFrom rasterPrep addColorTable makeNiceTif addVat
#' @keywords internal


unet_assemble_map <- function(patches_dir, output_file, config, write_probs = FALSE, erase = NULL) {
   
   
   STRIP_CELLS <- 5e7                                                          # cells per strip (x classes for probabilities)
   
   site <- toupper(config$site)
   
   # ----- Load metadata -----
   meta <- jsonlite::fromJSON(file.path(patches_dir, 'map_metadata.json'))
   n_rows <- meta$n_rows_rast
   n_cols <- meta$n_cols_rast
   original_classes <- config$classes
   n_classes <- length(original_classes)
   
   preds_file <- file.path(patches_dir, paste0(site, '_map_preds.bin'))
   if(!file.exists(preds_file))
      stop('Predictions not found: ', preds_file)
   if(file.size(preds_file) != as.numeric(n_rows) * n_cols)
      stop('Predictions file ', preds_file, ' is the wrong size for a ', n_cols, ' x ', n_rows, ' raster')
   
   template <- rast(nrows = n_rows, ncols = n_cols,
                    xmin = meta$rast_xmin, xmax = meta$rast_xmax,
                    ymin = meta$rast_ymin, ymax = meta$rast_ymax,
                    crs = meta$crs)
   
   
   # ----- Write classified raster, a strip at a time -----
   # Predictions are uint8 0-based class indices (rows, cols, row-major), 255 = nodata
   message(sprintf('Assembling %d x %d map (%d classes)...', n_cols, n_rows, n_classes))
   dir.create(dirname(output_file), showWarnings = FALSE, recursive = TRUE)
   f0 <- file.path(dirname(output_file), paste0('zz_', sub('\\.tif$', '', basename(output_file)), '_0.tif'))
   
   lookup <- rep(NA_integer_, 256)                                             # 0-based index + 1 -> original class; 255 -> NA
   lookup[seq_len(n_classes)] <- as.integer(original_classes)
   strip_rows <- max(1, floor(STRIP_CELLS / n_cols))
   n_valid <- 0
   seen <- rep(FALSE, n_classes)
   
   if(!is.null(erase)) {                                                       # rasterize erase polygons to the map grid (on disk if large)
      erase_rast <- rasterize(project(erase, crs(template)), template, background = 0,
                              filename = paste0(tempfile(), '.tif'), datatype = 'INT1U')
      readStart(erase_rast)
      on.exit(try(readStop(erase_rast), silent = TRUE), add = TRUE)
   }
   
   con <- file(preds_file, 'rb')
   on.exit(try(close(con), silent = TRUE), add = TRUE)
   result_rast <- rast(template)
   writeStart(result_rast, f0, overwrite = TRUE, datatype = 'INT1U')
   for(r in seq(1, n_rows, by = strip_rows)) {
      nr <- min(strip_rows, n_rows - r + 1)
      v <- readBin(con, 'integer', n = nr * n_cols, size = 1, signed = FALSE)
      out <- lookup[v + 1]
      if(!is.null(erase))
         out[readValues(erase_rast, row = r, nrows = nr) == 1] <- NA
      n_valid <- n_valid + sum(!is.na(out))
      seen <- seen | (seq_len(n_classes) - 1) %in% v
      writeValues(result_rast, out, r, nr)
   }
   writeStop(result_rast)
   close(con)
   
   
# ----- Color table and VAT -----
classes <- read_pars_table('classes')

# Determine which class column to use (subclass, or reclassified e.g. ICS_V5)
class_col <- if(!is.null(config$reclass) && nzchar(config$reclass)) config$reclass else 'subclass'
name_col  <- paste0(class_col, '_name')
color_col <- paste0(class_col, '_color')

# Build a deduplicated lookup table for the relevant class column
class_lookup <- unique(classes[, c(class_col, name_col, color_col)])
class_lookup <- class_lookup[!is.na(class_lookup[[class_col]]), ]
names(class_lookup) <- c('subclass', 'name', 'color')

# Build VAT from our predicted classes
pred_classes <- sort(original_classes[seen])
vat <- data.frame(value = pred_classes, subclass = as.integer(pred_classes))
vat <- merge(vat, class_lookup, by = 'subclass', sort = TRUE)

vat2 <- data.frame(
   value = vat$value,
   color = vat$color,
   category = paste0('[', vat$subclass, '] ', vat$name)
)

vrt_file <- addColorTable(f0, table = vat2)

makeNiceTif(source = vrt_file, destination = output_file, overwrite = TRUE,
            overviewResample = 'nearest', stats = FALSE, vat = TRUE)
addVat(output_file, attributes = vat)

unlink(Sys.glob(sub('\\.tif$', '.*', f0)))                                 # delete temp file, its .vrt, and any sidecars


# ----- Optional probability layers -----
if(write_probs) {
   message('Writing probability layers...')
   probs_file <- file.path(patches_dir, paste0(site, '_map_probs.bin'))
   if(!file.exists(probs_file))
      stop('Probabilities not found: ', probs_file)
   prob_file <- sub('\\.tif$', '_probs.tif', output_file)
   prob_stack <- rast(template, nlyrs = n_classes)
   names(prob_stack) <- paste0('prob_', original_classes)
   
   strip_rows <- max(1, floor(STRIP_CELLS / (n_cols * n_classes)))
   con <- file(probs_file, 'rb')                                              # float32 (rows, cols, classes), NaN = nodata
   writeStart(prob_stack, prob_file, overwrite = TRUE, datatype = 'FLT4S')
   for(r in seq(1, n_rows, by = strip_rows)) {
      nr <- min(strip_rows, n_rows - r + 1)
      v <- readBin(con, 'double', n = nr * n_cols * n_classes, size = 4, endian = 'little')
      v[is.nan(v)] <- NA
      v <- matrix(v, ncol = n_classes, byrow = TRUE)                           # (cells, classes)
      writeValues(prob_stack, as.vector(v), r, nr)                             # layer by layer
   }
   writeStop(prob_stack)
   close(con)
   message('Probability layers saved to: ', prob_file)
}


mpix <- n_valid / 1e6
message(sprintf('Map assembled: %s (%.1f M valid pixels)', output_file, mpix))

invisible(list(output_file = output_file, mpix = mpix))
}
