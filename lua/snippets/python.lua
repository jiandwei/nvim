local parse = require('luasnip').parser.parse_snippet

return {
  parse({ trig = 'pydef', name = 'Python function' }, [=[def ${1:name}(${2:args}):
	${0:pass}]=]),
  parse({ trig = 'pymain', name = 'Python main' }, [=[def main():
	${1:pass}


if __name__ == "__main__":
	main()
$0]=]),
  parse({ trig = 'pandas', name = 'Import pandas' }, [=[import pandas as pd
$0]=]),
  parse({ trig = 'numpy', name = 'Import NumPy' }, [=[import numpy as np
$0]=]),
  parse({ trig = 'pyplot', name = 'Import pyplot' }, [=[import matplotlib.pyplot as plt
$0]=]),
  parse({ trig = 'pyread', name = 'Read CSV' }, [=[${1:df} = pd.read_csv("${2:data.csv}")
$0]=]),
}
