(function_definition
  body: (block) @function.inner) @function.outer
(decorated_definition (function_definition)) @function.outer
(class_definition
  body: (block) @class.inner) @class.outer
(decorated_definition (class_definition)) @class.outer
(if_statement
  consequence: (block) @conditional.inner) @conditional.outer
(while_statement
  body: (block) @loop.inner) @loop.outer
(for_statement
  body: (block) @loop.inner) @loop.outer
