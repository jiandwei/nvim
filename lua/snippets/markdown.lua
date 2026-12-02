local parse = require('luasnip').parser.parse_snippet

return {
  parse({ trig = 'mdlink', name = 'Markdown link' }, [=[[${1:text}](${2:url})$0]=]),
  parse({ trig = 'mdtable', name = 'Markdown table' }, [=[| ${1:Column 1} | ${2:Column 2} |
| --- | --- |
| ${3:value} | ${4:value} |
$0]=]),
  parse({ trig = 'mdcode', name = 'Fenced code block' }, [=[```${1:language}
$0
```]=]),
}
