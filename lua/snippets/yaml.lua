local parse = require('luasnip').parser.parse_snippet

return {
  parse({ trig = 'ymlkv', name = 'YAML key and value' }, [=[${1:key}: ${2:value}$0]=]),
  parse({ trig = 'qhtml', name = 'Quarto HTML options' }, [=[format:
  html:
    toc: true
    number-sections: true
    code-fold: true
$0]=]),
  parse({ trig = 'qexecute', name = 'Quarto execute options' }, [=[execute:
  echo: true
  warning: false
  message: false
$0]=]),
}
