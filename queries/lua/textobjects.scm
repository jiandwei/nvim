(function_declaration
  body: (_) @function.inner) @function.outer
(function_definition
  body: (_) @function.inner) @function.outer
(if_statement
  consequence: (block) @conditional.inner) @conditional.outer
(while_statement
  body: (_) @loop.inner) @loop.outer
(for_statement
  body: (_) @loop.inner) @loop.outer
(repeat_statement
  body: (_) @loop.inner) @loop.outer
