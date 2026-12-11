#' Names for the channels of a U-Net input stack
#'
#' Channels are stacked in the order of `orthos`, with all bands of each ortho together (see
#' [unet_build_input_stack()]). Each channel is named `<ortho>:<band>`, e.g.,
#' `17Jun22_ESS_Mid_Mica_Ortho.tif:3`. These names are saved with prepped data and fitted
#' models so a model trained on a subset of orthos (`use_orthos`) gets the right channels at
#' prediction time.
#'
#' @param orthos Vector of ortho file names, in stack order
#' @param bands Number of bands for each ortho
#' @returns Character vector of channel names
#' @keywords internal


unet_channel_names <- function(orthos, bands) {


   paste0(rep(orthos, bands), ':', sequence(bands))
}
