local parse = require('luasnip').parser.parse_snippet

return {
  parse({ trig = 'rfun', name = 'R function' }, [=[${1:name} <- function(${2:x}) {
  ${0:x}
}]=]),
  parse({ trig = 'tidy', name = 'Load tidyverse' }, [=[library(tidyverse)
$0]=]),
  parse({ trig = 'rread', name = 'Read CSV' }, [=[${1:df} <- readr::read_csv("${2:data.csv}")
$0]=]),
  parse({ trig = 'rpipe', name = 'dplyr pipeline' }, [=[${1:df} |>
  ${0:dplyr::filter()}]=]),
  parse({ trig = 'rplot', name = 'ggplot scatterplot' }, [=[ggplot(${1:df}, aes(x = ${2:x}, y = ${3:y})) +
  geom_point()
$0]=]),
  parse({ trig = 'rsummary', name = 'Grouped summary' }, [=[${1:df} |>
  dplyr::group_by(${2:group}) |>
  dplyr::summarise(${3:mean_value} = mean(${4:value}, na.rm = TRUE))
$0]=]),
}
