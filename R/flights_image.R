#' Create cached images of orthophotos for display in `screen`
#' 
#' @param data raster of ortho image
#' @param cdir cache directory 
#' @param file File name to write cache to
#' @param rgb RGB bands, in order (reversed for Mica)
#' @param extent Extent of image; one of `full`, `inset1`, or `inset2`
#' @param footprint footprint shapefile object
#' @param pixels Maximum resolution in pixels
#' @importFrom grDevices dev.off png
#' @keywords internal


flights_image <- function(data, cdir, file, rgb, extent, footprint, pixels = 1200) {
   
   
   cache <- file.path(cdir, paste0(file_path_sans_ext(file), '_', extent, '.png'))
   
   
   if(extent == 'full') {                                         # figure out the extent
      s <- c(ncol(data), nrow(data))
      size <- s / max(s) * pixels
   }
   else
      size <- pixels / rep(2, 2)
   
   
   if(!all(is.na(values(data)))) {                               # if data (presumably an inset) isn't all nodata
      png(cache, width = size[1], height = size[2])                  # open up .png output
      
      if(nlyr(data) == 1)
         plot(data, col = map.pal('viridis'), breaks = 25, 
              breakby = 'cases', legend = FALSE, axes = FALSE, 
              mar = 0.5)                                          # single band images
      else
         plotRGB(robust_stretch(data[[rgb]]), 1, 2, 3, scale = 255,
                 mar = 0.5)                                       # RGBs
      
      if(extent == 'full')
         lines(footprint, lwd = 3, col = 'red')                      # and the boundary
      
      dev.off()
   }
}



#' Linear stretch that isn't blown out by small, very bright areas
#'
#' A standard 2-98% stretch fails when bright features (beaches, sun glint, breaking
#' waves) cover more than ~2% of the image: the upper limit lands on the beach and
#' the vegetation ends up crammed into the bottom of the range. Here the upper limit
#' is capped at `k` times the median-to-90th-percentile spread above the median, so
#' it tracks the bulk of the scene. Bright features saturate to white. For images
#' without such features, the cap is usually above the 98th percentile and the
#' result is the usual 2-98% stretch. Zeros are treated as nodata.
#'
#' @param x SpatRaster with 3 bands (in R, G, B order)
#' @param k Multiplier on the median-to-90th-percentile spread for the upper limit
#' @param n Sample size for estimating quantiles
#' @returns SpatRaster scaled to 0-255
#' @importFrom terra spatSample stretch ncell nlyr
#' @keywords internal


robust_stretch <- function(x, k = 1.5, n = 200000) {


   s <- spatSample(x, min(n, ncell(x)), method = 'regular', na.rm = TRUE)
   for(i in 1:nlyr(x)) {
      v <- s[[i]]
      v <- v[!is.na(v) & v != 0]                                  # zeros are nodata at image edges
      if(length(v) == 0)
         next
      q <- quantile(v, c(0.02, 0.5, 0.9, 0.98), names = FALSE)
      hi <- min(q[4], q[2] + k * (q[3] - q[2]))                   # cap upper limit relative to the bulk of the image
      if(hi <= q[1])
         hi <- q[4]
      x[[i]] <- stretch(x[[i]], smin = q[1], smax = hi)
   }
   x
}