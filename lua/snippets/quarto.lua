local parse = require('luasnip').parser.parse_snippet

return {
  parse({ trig = 'qdoc', name = 'Quarto document header' }, [=[---
title: "${1:Title}"
author: "${2:Author}"
format: ${3:html}
---

$0]=]),
  parse({ trig = 'qpy', name = 'Quarto Python chunk' }, [=[```{python}
#| label: ${1:py-example}
$0
```]=]),
  parse({ trig = 'qr', name = 'Quarto R chunk' }, [=[```{r}
#| label: ${1:r-example}
$0
```]=]),
  parse({ trig = 'qlua', name = 'Quarto Lua code fence' }, [=[```{lua}
$0
```]=]),
  parse({ trig = 'qfig', name = 'Quarto R figure' }, [=[```{r}
#| label: fig-${1:example}
#| fig-cap: "${2:Caption}"
$0
```]=]),
  parse({ trig = 'qcallout', name = 'Quarto callout' }, [=[::: {.callout-${1:note}}
## ${2:Title}

$0
:::]=]),
  parse({ trig = 'qcite', name = 'Quarto citation' }, [=[[@${1:key}]$0]=]),
  parse({ trig = 'qref', name = 'Quarto cross-reference' }, [=[@${1:fig-label}$0]=]),
}
