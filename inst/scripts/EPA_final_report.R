# do model runs for final EPA report, December 2026



# get 3 multispectral low tide, 1 DEM low tide, and 1 high tide (multispectral or SWIR) for each site
gather('ess', pattern = '17Jun22_ESS_Mid_Mica_Ortho|15Jul22_ESS_MidIn_Mica_Ortho|06Oct21_ESS_Low_Mica_Ortho|06Oct21_ESS_Low_Mica_DEM|21Jun2023_ESS_High_Mica_Ortho', delete_bad_classes = TRUE, update = FALSE, replace_caches = TRUE)
gather('peg', pattern = '22Jun23_PEG_Mid_Mica_Ortho|26Jul22_PEG_Mid_Mica_Ortho|30Sep22_PEG_Mid_Mica_Ortho|30Sep22_PEG_Mid_Mica_DEM|09Jun21_PEG_High_SWIR_Ortho', delete_bad_classes = TRUE, update = FALSE, replace_caches = TRUE)
gather('wel', pattern = '30Jun23_WEL_Mid_Mica_Ortho|02Aug23_WEL_Mid_Mica_Ortho|05Oct23_WEL_Mid_Mica_Ortho|05Oct23_WEL_Mid_Mica_DEM|24Aug22_WEL_High_SWIR_Ortho', delete_bad_classes = TRUE, update = FALSE, replace_caches = TRUE)
gather('rr', pattern = '09Jun2023_RR_Mid_Mica_Ortho|07Aug2023_RR_Mid_Mica_Ortho|28Sep22_RR_Mid_Mica_Ortho|29Oct21_RR_Low_Mica_DEM|07Jul21_RR_High_SWIR_Ortho', delete_bad_classes = TRUE, update = FALSE, replace_caches = TRUE)
gather('wes', pattern = '07Jun22_WES_Mid_Mica_Ortho|12Jul23_WES_Mid_Mica_Ortho|05Oct20_WES_Low_Mica_Ortho|05Oct20_WES_Low_Mica_DEM|26Jul19_WES_High_Mica_Ortho', delete_bad_classes = TRUE, update = FALSE, replace_caches = TRUE)


# build NDVI and NDRE for 3 low-tide multispectrals
derive(site = 'ess', pattern1 = c('17Jun22_ESS_Mid_Mica_Ortho.tif', '15Jul22_ESS_MidIn_Mica_Ortho.tif', '06Oct21_ESS_Low_Mica_Ortho.tif'), metrics = c('NDVI', 'NDRE'), flights_prep = TRUE)
derive(site = 'peg', pattern1 = c('22Jun23_PEG_Mid_Mica_Ortho.tif', '26Jul22_PEG_Mid_Mica_Ortho.tif', '30Sep22_PEG_Mid_Mica_Ortho.tif'), metrics = c('NDVI', 'NDRE'), flights_prep = TRUE)
derive(site = 'wel', pattern1 = c('30Jun23_WEL_Mid_Mica_Ortho.tif', '02Aug23_WEL_Mid_Mica_Ortho.tif', '05Oct23_WEL_Mid_Mica_Ortho.tif' ), metrics = c('NDVI', 'NDRE'), flights_prep = TRUE)
derive(site = 'rr', pattern1 = c('09Jun2023_RR_Mid_Mica_Ortho.tif', '07Aug2023_RR_Mid_Mica_Ortho.tif', '28Sep22_RR_Mid_Mica_Ortho.tif' ), metrics = c('NDVI', 'NDRE'), flights_prep = TRUE)
derive(site = 'wes', pattern1 = c('07Jun22_WES_Mid_Mica_Ortho.tif', '12Jul23_WES_Mid_Mica_Ortho.tif', '05Oct20_WES_Low_Mica_Ortho.tif'), metrics = c('NDVI', 'NDRE'), flights_prep = TRUE)


# prepare data for U-Net
unet_prep('primary_ess', save_gis = TRUE)
unet_prep('primary_peg', save_gis = TRUE)
unet_prep('primary_wel', save_gis = TRUE)
unet_prep('primary_rr', save_gis = TRUE)
unet_prep('primary_wes', save_gis = TRUE)


# train U-Net models
train('primary_ess')
train('primary_peg')
train('primary_wel')
train('primary_rr')
train('primary_wes')


# gather with synthetic water plots
gather('ess', drone = FALSE, drop_errors = TRUE, make_water = TRUE, delete_bad_classes = TRUE)


# on marsh02        # note: these two runs have been abandoned. They didn't help.
train('primary_ess', train = 'train_ess_1', local = TRUE)      # omit high tide ortho
train('primary_ess', train = 'train_ess_2', local = TRUE, comment = 'just NIR for high tide')


# back to Unity
unet_importance(1745)
assess(1745)


train('primary_ess', train = 'train_ess', comment = 'just 4 high-importance layers: low spring/summer/fall, high spring')

train('primary_ess', train = 'train_ess2', comment = 'drop NDVI/NDRE', resources = list(walltime = '2:00:00'))
train('primary_ess', train = 'train_ess3', comment = 'drop NDVI/NDRE and DEM', resources = list(walltime = '2:00:00'))
train('primary_ess', train = 'train_ess4', comment = 'drop NDVI/NDRE and high tide', resources = list(walltime = '2:00:00'))


train('primary_ess', train = 'train_cosine', comment = 'all layers, cosine LR decay', resources = list(walltime = '2:00:00'))

map(1745, resources = list(walltime = '2:00:00', memory = 500))


train('primary_ess', train = 'train_cosine_20', comment = 'all layers, cosine LR decay, 20 epochs', resources = list(walltime = '1:00:00'))

map(1751)         # new version of map runs in strips!
pretty_map(9105, legend = 'top right', scalebar = 'bottom right')


gather('peg', pattern = 'peg_high_mica_ortho', update = FALSE, replace_caches = TRUE, field = FALSE)     # get candidate high-tide Mica orthos
gather('wel', pattern = 'wel_high_mica_ortho', update = FALSE, replace_caches = TRUE, field = FALSE)     # get candidate high-tide Mica orthos
gather('rr', pattern = 'rr_high_mica_ortho', update = FALSE, replace_caches = TRUE, field = FALSE)       # get candidate high-tide Mica orthos

gather('wes', pattern = 'wes_high_mica_ortho', update = FALSE, replace_caches = TRUE, field = FALSE)     # get candidate high-tide Mica orthos



gather('wes', drone = FALSE, drop_errors = TRUE, make_water = TRUE, delete_bad_classes = TRUE)     # get water plots 
unet_prep('primary_wes', save_gis = TRUE)

gather('peg', drone = FALSE, drop_errors = TRUE, make_water = TRUE, delete_bad_classes = TRUE)     # get water plots 
unet_prep('primary_peg', save_gis = TRUE)
gather('rr', drone = FALSE, drop_errors = TRUE, make_water = TRUE, delete_bad_classes = TRUE)     # get water plots 
gather('wel', drone = FALSE, drop_errors = TRUE, make_water = TRUE, delete_bad_classes = TRUE)     # get water plots 

train('primary_peg', train = 'train_cosine_20', comment = 'all layers, cosine LR decay, 20 epochs', resources = list(walltime = '1:00:00'))
train('primary_wes', train = 'train_cosine_20', comment = 'all layers, cosine LR decay, 20 epochs', resources = list(walltime = '1:00:00'))

map(1752, pretty_map = TRUE)
map(1753, pretty_map = TRUE)

unet_prep('primary_rr', save_gis = TRUE)

unet_prep('primary_wel', save_gis = TRUE)






pretty_map(9105, legend = 'top right', scalebar = 'bottom right')
pretty_map(9106)
pretty_map(9107)



train('primary_rr', train = 'train_cosine_20', comment = 'all layers, cosine LR decay, 20 epochs', resources = list(walltime = '1:00:00'))
train('primary_wel', train = 'train_cosine_20', comment = 'all layers, cosine LR decay, 20 epochs', resources = list(walltime = '1:00:00'))

### here ###



map(1756, pretty_map = TRUE)
map(1757, pretty_map = TRUE)






pretty_map(9105, footprint_color = NA)
# pretty_map(9106, footprint_color = NA)
pretty_map(9107, footprint_color = NA)
pretty_map(9109, footprint_color = NA)
pretty_map(9110, footprint_color = NA)

