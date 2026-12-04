(function_definition
  body: (_) @function.inner) @function.outer
(if_statement
  consequence: (_) @conditional.inner) @conditional.outer
(while_statement
  body: (_) @loop.inner) @loop.outer
(for_statement
  body: (_) @loop.inner) @loop.outer
(repeat_statement
  body: (_) @loop.inner) @loop.outer
