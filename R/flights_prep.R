#' Prepare flights data after `gather`
#' 
#' Run by `gather`, this 
#' 1. Gets percent missing for each ortho (checks for updated orthos from
#'    missing_filestamp in flights database)
#' 2. Makes a raster of number of orthos with a missing value in each cell
#'    (redoes this if any orthos change)
#' 3. Gets number of bands for each ortho
#' 4. Caches images for `screen` (checks to see if images are outdated with
#'    respect to orthos)
#' The flights database is updated accordingly.
#'
#' @param site site, using 3 letter abbreviation
#' @param replace_caches If TRUE, all cached images (used for `screen`) are replaced
#' @param cache If TRUE, cache images for `screen`. If set to FALSE, these flights
#'    will be blank in `screen`.
#' @importFrom terra rast setValues writeRaster compareGeom resample
#' @importFrom rasterPrep makeNiceTif assessType
#' @importFrom lubridate now
#' @keywords internal

flights_prep <- function(site, replace_caches = FALSE, cache = TRUE) {
   
   
   message('\nRunning flights_prep...')
   
   lock <- file.path(resolve_dir(the$reportsdir, site), 'all_missing',
                     paste0('flights_prep_', toupper(site), '.lock'))
   flights_prep_lock(lock, site)                                              # only one flights_prep per site at a time
   on.exit(unlink(lock, recursive = TRUE), add = TRUE)
   
   db <- build_flights_db(site)                                               # update flights database
   
   dir <- resolve_dir(the$flightsdir, site)
   fd <- file.mtime(file.path(dir, db$db$name))                               # file dates on disk
   
   
   update <- is.na(fd) | is.na(db$db$missing_filestamp) | 
      nchar(db$db$missing_filestamp) == 0
   update[!update] <- db$db$missing_filestamp[!update] < fd[!update]          # files that are new or outdated
   
   
   if(any(update)) {                                                          # if any files have been updated, we have to read them all
      
      message('Updating missing value counts for ', 
              sum(update), ' orthos and all_miss raster...')
      
      sites <- read_pars_table('sites')    
      footprint <- vect(vector_file(resolve_dir(the$shapefilesdir, site),
                                    paste0(toupper(site), '_footprint')))     # footprint (GeoPackage or shapefile)
      
      for(i in seq_len(nrow(db$db))) {                                        #    for each ortho,
         
         x <- rast(file.path(dir, db$db$name[i]))[[1]]                        #       read raster (* we assume NAs are shared across all bands)
         if(i == 1) {                                                         #       if first one,
            footprint <- match_vect(footprint, x, paste0(toupper(site), '_footprint'), 
                                    db$db$name[i])                            #          projections must match (fatal if not)
            fp <- strict_crs(mask(setValues(x, 1), footprint))                #          footprint (1 inside, NA in border)
            inside <- as.numeric(global(fp, 'sum', na.rm = TRUE))             #          count of cells in footprint
            border <- as.numeric(global(is.na(fp), 'sum'))                    #          and of cells in border
            all_miss <- setValues(x, 0)                                       #          create missing raster
         }
         
         check_crs(x, all_miss, db$db$name[i], db$db$name[1])                 #       all orthos must share a projection (fatal if not)
         if(!compareGeom(x, all_miss, stopOnError = FALSE))                   #       if extents don't match (floating-point alignment artifact),
            x <- resample(x, all_miss, method = 'near')                      #          snap to all_miss grid
         all_miss <- all_miss + is.na(x)                                      #       and count missing
         
         if(update[i]) {                                                      #       if this file needs updating,
            db$db$pct_missing[i] <- 
               round(((as.numeric(global(is.na(x), 'sum')) - border) / 
                         inside * 100), 2)                                    #          get percent missing
            db$db$bands[i] <- nlyr(rast(file.path(dir, db$db$name[i])))       #          get number of bands
         }
      }
      
      db$db$missing_filestamp[update] <- now()                                # update missing_filestamp
      
      rd <- resolve_dir(the$reportsdir, site)
      all_miss <- strict_crs(mask(all_miss, footprint))
      am <- file.path(rd, 'all_missing', paste0('all_miss_', toupper(site)))
      
      writeRaster(all_miss, paste0(am, '000.tif'), overwrite = TRUE,
                  datatype = 'INT2S', 
                  NAflag = assessType('INT2S')$noDataValue)                   # save all_miss, count of missing values in all rasters
      
      makeNiceTif(source = paste0(am, '000.tif'), 
                  destination = paste0(am, '.tif'), 
                  overwrite = TRUE,                               
                  overviewResample = 'average', stats = TRUE)                 # make a nice TIFF
      
      unlink(paste0(am, '000.*'))
   }
   else
      message('   Missing value counts are all up-to-date')
   
   save_flights_db(db$db, db$db_name)                                         # save the flights database
   
   if(cache)
      flights_cache(site, replace_caches = replace_caches)                    # cache missing or outdated ortho images for screen
}



#' Take the per-site lock for flights_prep, or stop
#'
#' `flights_prep` writes fixed-name temporary files (`all_miss_<SITE>000.tif`), so two runs for
#' the same site at once (e.g., duplicate batch jobs) clobber each other. The lock is a directory,
#' as `dir.create` is atomic. A lock left by a crashed job must be removed by hand; the error
#' message says where it is and who made it.
#'
#' @param lock Path to the lock directory
#' @param site Site, for the error message
#' @keywords internal


flights_prep_lock <- function(lock, site) {
   
   
   if(!dir.exists(dirname(lock)))
      dir.create(dirname(lock), recursive = TRUE)
   
   if(!dir.create(lock, showWarnings = FALSE)) {                              # someone else has it
      info <- file.path(lock, 'owner.txt')
      who <- if(file.exists(info)) paste(readLines(info, warn = FALSE), collapse = '; ') else 'unknown'
      stop('flights_prep is already running for site ', site, ' (', who, '). ',
           'If that job is dead, delete ', lock, ' and try again.', call. = FALSE)
   }
   
   writeLines(paste0('host ', Sys.info()[['nodename']], ', pid ', Sys.getpid(),
                     ', slurm job ', Sys.getenv('SLURM_JOB_ID', 'none'), ', started ', 
                     format(Sys.time(), '%Y-%m-%d %H:%M:%S %Z')),
              file.path(lock, 'owner.txt'))
}
