local parse = require('luasnip').parser.parse_snippet

return {
  parse({ trig = 'txeq', name = 'LaTeX equation' }, [=[\\begin{equation}
  $0
\\end{equation}]=]),
  parse({ trig = 'txfig', name = 'LaTeX figure' }, [=[\\begin{figure}[htbp]
  \\centering
  \\includegraphics[width=\\linewidth]{${1:figure.pdf}}
  \\caption{${2:Caption}}
  \\label{fig:${3:label}}
\\end{figure}
$0]=]),
  parse({ trig = 'txsec', name = 'LaTeX section' }, [=[\\section{${1:Title}}
$0]=]),
}
