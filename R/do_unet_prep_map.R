#' Prepare map patches for U-Net prediction (worker)
#'
#' Builds the normalized input stack for the full ortho extent (or a clipped
#' region) and lays out a grid of overlapping patches for GPU prediction. Reuses
#' `unet_build_input_stack()` to ensure identical normalization to training.
#'
#' To keep memory low, patches are not cut here. The stack is written once, a
#' strip at a time, as a raw float32 array (`<SITE>_map_stack.bin`, rows x cols
#' x channels, C order), along with a uint8 valid mask (`<SITE>_map_valid.bin`,
#' 1 = valid), a patch-origin CSV, and `map_metadata.json`.
#' `predict_unet_map.py` memory-maps these and cuts patches on the fly. Memory
#' use is dominated by building the input stack, not by the patch overlap.
#'
#' Output goes to `<site>/unet/<model>/map_patches/` (or
#' `map_patches_clip_<n>/` when clipped).
#'
#' @param model The model name (base name of the prep `.yml`)
#' @param clip Optional clip extent, vector of `xmin`, `xmax`, `ymin`, `ymax`
#' @importFrom yaml read_yaml
#' @importFrom terra rast crop ext res crs nlyr values nrow ncol
#' @export


do_unet_prep_map <- function(model, clip = NULL) {
   
   
   config <- read_yaml(file.path(the$parsdir, 'unet', paste0(model, '.yml')))
   config$site <- tolower(config$site)                   # we want to use lowercase for site names
   
   MAP_OVERLAP <- if(!is.null(config$mapping_overlap)) config$mapping_overlap else 0.5
   MAP_FORMAT <- 2                                                             # map_patches layout version; 1 = old pre-cut patches .npy
   STRIP_CELLS <- 5e7                                                          # cells x channels per strip when writing the stack (~400 MB as doubles)
   
   config$fpath <- resolve_dir(the$flightsdir, config$site)
   config$orthos <- unet_ortho_files(config$orthos, config$fpath)            # add missing .tif; all orthos must exist
   config$bands <- unlist(lapply(config$orthos, function(x)
      nlyr(rast(file.path(config$fpath, x)))))
   config$n_channels <- sum(config$bands)
   
   config$type <- rep('image', length(config$orthos))
   config$type[grep('__NDVI', config$orthos)] <- 'ndvi'
   config$type[grep('__NDWIg', config$orthos)] <- 'ndwi'
   config$type[grep('__NDRE', config$orthos)] <- 'ndre'
   config$type[grep('DEM', config$orthos)] <- 'dem'
   config$type[config$type == 'image' & config$bands == 1] <- 'scalar'
   
   
   # ----- Output directory -----
   model_dir <- file.path(resolve_dir(the$unetdir, config$site), model)
   if(!is.null(clip)) {
      site_crs <- crs(rast(file.path(config$fpath, config$orthos[1])))
      clip_tag <- paste0('clip_', round(extent_area(clip, crs = site_crs)), '_ha')
      output_dir <- file.path(model_dir, paste0('map_patches_', clip_tag))
   }
   else {
      output_dir <- file.path(model_dir, 'map_patches')
   }
   
   
   # ----- Check if already done -----
   # Reuse existing patches only if all generation parameters match. When in
   # doubt (e.g. no metadata from a pre-check version), rebuild.
   origins_file <- file.path(output_dir, 'patch_origins.csv')
   meta_file <- file.path(output_dir, 'map_metadata.json')
   if(file.exists(origins_file)) {
      reason <- NULL
      fmt <- function(x) if(length(x) == 0) '<missing>' else paste(as.character(x), collapse = ', ')
      if(!file.exists(meta_file)) {
         reason <- 'no metadata (predates change-detection)'
      } else {
         prior <- jsonlite::read_json(meta_file)
         stack_ok <- !is.null(prior$stack_file) && file.exists(file.path(output_dir, prior$stack_file)) &&
            !is.null(prior$valid_file) && file.exists(file.path(output_dir, prior$valid_file))
         current_clip <- if(is.null(clip)) 'none' else clip
         prior_clip <- if(is.list(prior$clip)) unlist(prior$clip) else prior$clip
         if(!identical(as.integer(prior$format), as.integer(MAP_FORMAT)) || !stack_ok)
            reason <- 'old map patch format or missing stack files'
         else if(!isTRUE(all.equal(prior$mapping_overlap, MAP_OVERLAP)))
            reason <- paste0('mapping_overlap changed (', fmt(prior$mapping_overlap),
                             ' -> ', fmt(MAP_OVERLAP), ')')
         else if(!identical(as.integer(prior$patch_size), as.integer(config$patch)))
            reason <- paste0('patch_size changed (', fmt(prior$patch_size),
                             ' -> ', fmt(config$patch), ')')
         else if(!identical(unet_ortho_files(prior$orthos), as.character(config$orthos)))   # (older runs may have saved names without .tif)
            reason <- 'orthos list changed'
         else if(is.null(prior$channel_names))
            reason <- 'no channel names in metadata (predates use_orthos)'
         else if(!isTRUE(all.equal(prior_clip, current_clip)))
            reason <- 'clip changed'
      }
      if(is.null(reason)) {
         message('Map patches already exist at ', output_dir, '; skipping prep.')
         return(invisible(output_dir))
      }
      message('Rebuilding map patches: ', reason)
      unlink(output_dir, recursive = TRUE)
      dir.create(output_dir, showWarnings = FALSE, recursive = TRUE)
   }
   
   dir.create(output_dir, showWarnings = FALSE, recursive = TRUE)
   
   
   # ----- Build input stack (identical normalization to training) -----
   message('Building input stack for mapping...')
   input_stack <- unet_build_input_stack(config)
   
   if(!is.null(clip)) {
      message('Clipping to extent: ', paste(clip, collapse = ', '))
      input_stack <- crop(input_stack, ext(clip))
   }
   
   
   # ----- Calculate patch grid -----
   patch_size <- config$patch                                                  # pixels (e.g. 256)
   rez <- res(input_stack)[1]                                                  # cell size in map units
   stride <- patch_size * (1 - MAP_OVERLAP)                                    # stride in pixels
   
   rast_ext <- ext(input_stack)
   n_rows_rast <- nrow(input_stack)
   n_cols_rast <- ncol(input_stack)
   n_channels <- nlyr(input_stack)
   
   # Origins in pixel coordinates (0-indexed, top-left of each patch)
   col_origins <- seq(0, n_cols_rast - 1, by = stride)
   row_origins <- seq(0, n_rows_rast - 1, by = stride)
   
   # Ensure we cover the full extent (add a final patch at the edge if needed)
   if(tail(col_origins, 1) + patch_size < n_cols_rast)
      col_origins <- c(col_origins, n_cols_rast - patch_size)
   if(tail(row_origins, 1) + patch_size < n_rows_rast)
      row_origins <- c(row_origins, n_rows_rast - patch_size)
   
   # Remove duplicates and negatives
   col_origins <- sort(unique(pmax(col_origins, 0)))
   row_origins <- sort(unique(pmax(row_origins, 0)))
   
   # Build grid of all patch origins (row-major: col varies fastest)
   origins <- expand.grid(col = col_origins, row = row_origins)
   n_patches <- nrow(origins)
   
   message(sprintf('Tiling %d x %d raster into %d patches (%dx%d, %.0f%% overlap)',
                   n_cols_rast, n_rows_rast, n_patches,
                   patch_size, patch_size, MAP_OVERLAP * 100))
   
   
   # ----- Write normalized stack and valid mask to disk, a strip at a time -----
   # Rather than cutting (heavily overlapping) patches here, we write the stack
   # once as a raw float32 array, (rows, cols, channels) in C order, plus a uint8
   # valid mask (rows, cols). predict_unet_map.py memory-maps these and cuts
   # patches on the fly, so neither step ever holds the full raster in memory.
   # NA cells are written as 0 (as the model saw them in training) and flagged
   # invalid; a cell is invalid if ANY channel is NA.
   site_upper <- toupper(config$site)
   stack_file <- file.path(output_dir, paste0(site_upper, '_map_stack.bin'))
   valid_file <- file.path(output_dir, paste0(site_upper, '_map_valid.bin'))
   strip_rows <- max(1, floor(STRIP_CELLS / (n_cols_rast * n_channels)))      # rows per strip, to keep memory modest
   
   message(sprintf('Writing normalized stack (%d channels, %.1f GB) in strips of %d rows...',
                   n_channels, n_rows_rast * n_cols_rast * n_channels * 4 / 1e9, strip_rows))
   stack_con <- file(stack_file, 'wb')
   valid_con <- file(valid_file, 'wb')
   on.exit({try(close(stack_con), silent = TRUE); try(close(valid_con), silent = TRUE)}, add = TRUE)
   
   n_valid <- 0
   for(r in seq(1, n_rows_rast, by = strip_rows)) {
      nr <- min(strip_rows, n_rows_rast - r + 1)
      v <- values(input_stack, row = r, nrows = nr, mat = TRUE)                # (cells, channels), cells in row-major order
      bad <- rowSums(is.na(v)) > 0
      v[is.na(v)] <- 0                                                         # replace NA with 0 for model
      writeBin(as.vector(t(v)), stack_con, size = 4, endian = 'little')       # pixel-interleaved float32
      writeBin(as.raw(!bad), valid_con)                                        # 1 = valid, 0 = nodata
      n_valid <- n_valid + sum(!bad)
      message(sprintf('  Wrote rows %d-%d of %d', r, r + nr - 1, n_rows_rast))
   }
   close(stack_con)
   close(valid_con)
   rm(v, bad)
   gc()
   
   write.csv(origins, origins_file, row.names = FALSE)
   
   # Save metadata for predict and assemble
   meta <- list(
      site = config$site,
      model = model,
      format = MAP_FORMAT,
      n_patches = n_patches,
      patch_size = patch_size,
      mapping_overlap = MAP_OVERLAP,
      stride = as.integer(stride),
      n_channels = n_channels,
      n_rows_rast = n_rows_rast,
      n_cols_rast = n_cols_rast,
      n_valid = n_valid,
      stack_file = basename(stack_file),
      valid_file = basename(valid_file),
      rast_xmin = rast_ext$xmin,
      rast_xmax = rast_ext$xmax,
      rast_ymin = rast_ext$ymin,
      rast_ymax = rast_ext$ymax,
      resolution = rez,
      crs = as.character(crs(input_stack)),
      orthos = config$orthos,
      channel_names = unet_channel_names(config$orthos, config$bands),        # <ortho>:<band> for each channel, so models trained on a subset (use_orthos) can pick theirs
      clip = if(!is.null(clip)) clip else 'none'
   )
   jsonlite::write_json(meta, file.path(output_dir, 'map_metadata.json'), 
                        auto_unbox = TRUE, pretty = TRUE)
   
   
   message(sprintf('Map prep complete: %d patches (%.1f M valid cells) in %s', n_patches, n_valid / 1e6, output_dir))
   
   invisible(output_dir)
}
