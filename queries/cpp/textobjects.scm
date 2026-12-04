; inherits: c

(class_specifier
  body: (_) @class.inner) @class.outer
(for_range_loop
  body: (_) @loop.inner) @loop.outer
(lambda_expression
  body: (compound_statement) @function.inner) @function.outer
