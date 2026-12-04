; Programming textobjects for mini.ai.
(function_definition
  body: (compound_statement) @function.inner) @function.outer

(struct_specifier
  body: (_) @class.inner) @class.outer
(enum_specifier
  body: (_) @class.inner) @class.outer

(if_statement
  consequence: (_) @conditional.inner) @conditional.outer
(while_statement
  body: (_) @loop.inner) @loop.outer
(for_statement
  body: (_) @loop.inner) @loop.outer
(do_statement
  body: (_) @loop.inner) @loop.outer
