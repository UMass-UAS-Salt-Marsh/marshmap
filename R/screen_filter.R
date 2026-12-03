#' Filter/refilter images
#' 
#' @param input Shiny input object
#' @param output Shiny output object
#' @param session Shiny session object
#' @import shiny
#' @keywords internal


screen_filter <- function(input, output, session) {
   
   
   if(is.null(session$userData$db$deleted))
      session$userData$db$deleted <- FALSE                                                         #   defend against missing data
   
   sel <- !session$userData$db$deleted                                                             #    image list starts with everything that's not deleted
   sel <- sel & (input$revisit | (session$userData$db$score == 0 & !session$userData$db$repair))   #    exclude visited and repair unless revisit is selected
   if(!input$derive)
      sel <- sel & !grepl('derived', session$userData$db$portable, ignore.case = TRUE)             #    exclude derived orthos unless "include derived" is true
   
   if(input$filter != '')
      suppressWarnings(tryCatch({
         sel <- sel & (grepl(input$filter, session$userData$db$name, ignore.case = TRUE) |
                          grepl(input$filter, session$userData$db$portable, ignore.case = TRUE))   #    apply filter - now we have our complete list of images for this site
         removeNotification('regex_error', session = session)                                     #    regex is good now, so clear any error toast
      },
      error = function(cond) {
         showNotification(paste0('Invalid regular expression: ', input$filter),
                          id = 'regex_error', type = 'error', duration = 3,
                          session = session)                                                      #    toast (reusing id so they don't stack up while typing)
         return()
      }))
   else
      removeNotification('regex_error', session = session)
   
   session$userData$sel <- (1:length(session$userData$db$name))[sel]                               #    indices of selected files in database
}
