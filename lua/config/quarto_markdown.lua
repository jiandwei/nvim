local M = {}

-- Format only ordinary top-level Markdown blocks, leaving Quarto syntax intact.
local safe_types = {
  paragraph = true,
  atx_heading = true,
  pipe_table = true,
  list = true,
  block_quote = true,
}

local function safe_block(node, lines)
  if not safe_types[node:type()] then return false end
  local first, col, last, end_col = node:range()
  if col ~= 0 then return false end
  if end_col == 0 then last = last - 1 end
  if last < first then return false end
  for row = first + 1, last + 1 do
    local line = lines[row] or ''
    -- Skip Pandoc/Quarto extensions and any nested fences.
    if line:find('[{}@]') or line:find(':::', 1, true)
      or line:find('`', 1, true) or line:find('~', 1, true)
      or line:find('$', 1, true) or line:find('[', 1, true)
      or line:find('<', 1, true) or line:match('^%s*%-%-%-%s*$')
      or line:match('^%s*:%s') or line:find('\\', 1, true) then
      return false
    end
  end
  return true, first + 1, last + 1
end

local function collect(node, lines, blocks)
  if node:type() == 'document' or node:type() == 'section' then
    for child in node:iter_children() do
      collect(child, lines, blocks)
    end
  else
    local ok, first, last = safe_block(node, lines)
    if ok then blocks[#blocks + 1] = { first, last } end
  end
end

M.condition = function()
  return vim.fn.executable 'prettier' == 1
end

M.format = function(_, ctx, lines, callback)
  local ok, parser = pcall(vim.treesitter.get_string_parser, table.concat(lines, '\n') .. '\n', 'markdown')
  if not ok then return callback(nil, lines) end
  local trees = parser:parse()
  if not trees[1] then return callback(nil, lines) end

  -- Never format a malformed front matter or a document containing div fences.
  -- Divs can contain arbitrary Markdown; conservatively keep their contents.
  local first_line = lines[1] or ''
  if first_line:match('^%s*%*%*%*%s*$') then return callback(nil, lines) end
  local protected = {}
  local div_depth = 0
  local fence_char, fence_len
  local metadata = first_line:match('^%-%-%-%s*$') ~= nil
  local metadata_closed = not metadata
  for i, line in ipairs(lines) do
    if metadata then
      protected[i] = true
      if i > 1 and line:match('^%-%-%-%s*$') then
        metadata = false
        metadata_closed = true
      end
    else
      local fence = line:match('^%s*([`]+)') or line:match('^%s*(~+)')
      if fence_char then
        protected[i] = true
        if fence and fence:sub(1, 1) == fence_char and #fence >= fence_len
          and line:match('^%s*' .. fence_char .. '+%s*$') then
          fence_char, fence_len = nil, nil
        end
      elseif fence and #fence >= 3 then
        fence_char, fence_len = fence:sub(1, 1), #fence
        protected[i] = true
      elseif line:match('^%s*:::+%s*$') then
        protected[i] = true
        div_depth = math.max(0, div_depth - 1)
      elseif line:match('^%s*:::+') then
        protected[i] = true
        div_depth = div_depth + 1
      elseif div_depth > 0 then
        protected[i] = true
      end
    end
  end
  if not metadata_closed then return callback(nil, lines) end

  local blocks = {}
  collect(trees[1]:root(), lines, blocks)
  local result = vim.deepcopy(lines)
  local index = #blocks
  local function next_block()
    if index == 0 then return callback(nil, result) end
    local block = blocks[index]
    index = index - 1
    local first, last = unpack(block)
    if ctx.range and (first < ctx.range.start[1] or last > ctx.range['end'][1]) then
      return next_block()
    end
    for i = first, last do
      if protected[i] then return next_block() end
    end
    local input = table.concat(vim.list_slice(lines, first, last), '\n') .. '\n'
    local args = {
      'prettier', '--parser', 'markdown', '--prose-wrap', 'preserve',
      '--embedded-language-formatting', 'off', '--stdin-filepath',
      vim.api.nvim_buf_get_name(ctx.buf) .. '.md',
    }
    vim.system(args, { stdin = input, text = true, timeout = 4000 }, function(obj)
      vim.schedule(function()
        if obj.code == 0 and obj.stdout and obj.stdout ~= '' then
          local output = vim.split(obj.stdout:gsub('\n$', ''), '\n', { plain = true })
          for i = last, first, -1 do table.remove(result, i) end
          for i = #output, 1, -1 do table.insert(result, first, output[i]) end
        end
        next_block()
      end)
    end)
  end
  next_block()
end

M.range_args = true
return M
