# do model runs for final EPA report, December 2026



# get 3 multispectral low tide, 1 DEM low tide, and 1 high tide (multispectral or SWIR) for each site
gather('ess', pattern = '17Jun22_ESS_Mid_Mica_Ortho|15Jul22_ESS_MidIn_Mica_Ortho|06Oct21_ESS_Low_Mica_Ortho|06Oct21_ESS_Low_Mica_DEM|21Jun2023_ESS_High_Mica_Ortho', delete_bad_classes = TRUE)
gather('peg', pattern = '22Jun23_PEG_Mid_Mica_Ortho|26Jul22_PEG_Mid_Mica_Ortho|30Sep22_PEG_Mid_Mica_Ortho|30Sep22_PEG_Mid_Mica_DEM|09Jun21_PEG_High_SWIR_Ortho', delete_bad_classes = TRUE)
gather('wel', pattern = '30Jun23_WEL_Mid_Mica_Ortho|02Aug23_WEL_Mid_Mica_Ortho|05Oct23_WEL_Mid_Mica_Ortho|05Oct23_WEL_Mid_Mica_DEM|24Aug22_WEL_High_SWIR_Ortho', delete_bad_classes = TRUE)
gather('rr', pattern = '09Jun2023_RR_Mid_Mica_Ortho|07Aug2023_RR_Mid_Mica_Ortho|28Sep22_RR_Mid_Mica_Ortho|29Oct21_RR_Low_Mica_DEM|07Jul21_RR_High_SWIR_Ortho', delete_bad_classes = TRUE)
gather('wes', pattern = '07Jun22_WES_Mid_Mica_Ortho|12Jul23_WES_Mid_Mica_Ortho|05Oct20_WES_Low_Mica_Ortho|05Oct20_WES_Low_Mica_DEM|26Jul19_WES_High_Mica_Ortho', delete_bad_classes = TRUE)

# build NDVI and NDRE for 3 low-tide multispectrals
derive(site = 'ess', pattern1 = c('17Jun22_ESS_Mid_Mica_Ortho.tif', '15Jul22_ESS_MidIn_Mica_Ortho.tif', '06Oct21_ESS_Low_Mica_Ortho.tif'), metrics = c('NDVI', 'NDRE'), flights_prep = TRUE)
derive(site = 'peg', pattern1 = c('22Jun23_PEG_Mid_Mica_Ortho.tif', '26Jul22_PEG_Mid_Mica_Ortho.tif', '30Sep22_PEG_Mid_Mica_Ortho.tif'), metrics = c('NDVI', 'NDRE'), flights_prep = TRUE)
derive(site = 'wel', pattern1 = c('30Jun23_WEL_Mid_Mica_Ortho.tif', '02Aug23_WEL_Mid_Mica_Ortho.tif', '05Oct23_WEL_Mid_Mica_Ortho.tif' ), metrics = c('NDVI', 'NDRE'), flights_prep = TRUE)
derive(site = 'rr', pattern1 = c('09Jun2023_RR_Mid_Mica_Ortho.tif', '07Aug2023_RR_Mid_Mica_Ortho.tif', '28Sep22_RR_Mid_Mica_Ortho.tif' ), metrics = c('NDVI', 'NDRE'), flights_prep = TRUE)
derive(site = 'wes', pattern1 = c('07Jun22_WES_Mid_Mica_Ortho.tif', '12Jul23_WES_Mid_Mica_Ortho.tif', '05Oct20_WES_Low_Mica_Ortho.tif'), metrics = c('NDVI', 'NDRE'), flights_prep = TRUE)
