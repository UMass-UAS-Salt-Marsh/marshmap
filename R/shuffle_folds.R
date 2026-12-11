#' Shuffled validation fold indices, stratified by subclass
#'
#' Returns fold numbers 1:10, assigned at random but balanced within each subclass.
#' Used for the `bypoly` columns in field transects.
#'
#' @param x Vector of subclasses
#' @returns Integer vector of fold numbers, same length as `x`
#' @importFrom stats ave
#' @keywords internal


shuffle_folds <- function(x)
   ave(seq_along(x), x,
       FUN = function(y) base::sample(rep_len(1:10, length(y))))
