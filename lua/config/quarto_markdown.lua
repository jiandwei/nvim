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

  -- Keep original blank lines outside the replacement range.
  while first <= last and not (lines[first + 1] or ''):match('%S') do
    first = first + 1
  end
  while last >= first and not (lines[last + 1] or ''):match('%S') do
    last = last - 1
  end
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
  local selected = {}
  for _, block in ipairs(blocks) do
    local first, last = unpack(block)
    local include = not ctx.range or (first >= ctx.range.start[1] and last <= ctx.range['end'][1])
    for i = first, last do
      if protected[i] then include = false break end
    end
    if include then selected[#selected + 1] = block end
  end
  if #selected == 0 then return callback(nil, lines) end

  -- Run Prettier once, not once per paragraph. Standalone HTML comments
  -- isolate the safe blocks; no Quarto metadata or code is sent to Prettier.
  local function marker(i)
    return '<!-- quarto-format-boundary-' .. i .. ' -->'
  end
  local input = {}
  for i, block in ipairs(selected) do
    input[#input + 1] = marker(i)
    input[#input + 1] = ''
    vim.list_extend(input, vim.list_slice(lines, block[1], block[2]))
    input[#input + 1] = ''
  end
  input[#input + 1] = marker(#selected + 1)
  local args = {
    'prettier', '--parser', 'markdown', '--prose-wrap', 'preserve',
    '--embedded-language-formatting', 'off', '--stdin-filepath',
    vim.api.nvim_buf_get_name(ctx.buf) .. '.md',
  }
  vim.system(args, { stdin = table.concat(input, '\n') .. '\n', text = true, timeout = 8000 }, function(obj)
    vim.schedule(function()
      if obj.code ~= 0 or not obj.stdout then
        return callback('Quarto Markdown: Prettier failed or timed out', nil)
      end

      -- Refuse the entire Markdown edit if any boundary changed or vanished.
      local parts = {}
      local current = 0
      for _, line in ipairs(vim.split(obj.stdout, '\n', { plain = true })) do
        if line == marker(current + 1) and current <= #selected then
          current = current + 1
          parts[current] = {}
        elseif line:find('<!-- quarto-format-boundary-', 1, true) then
          return callback('Quarto Markdown: unexpected formatting boundary', nil)
        elseif current >= 1 and current <= #selected then
          parts[current][#parts[current] + 1] = line
        elseif line:match('%S') then
          return callback('Quarto Markdown: unexpected text outside formatting boundaries', nil)
        end
      end
      if current ~= #selected + 1 then
        return callback('Quarto Markdown: missing formatting boundary', nil)
      end

      local result = vim.deepcopy(lines)
      for i = #selected, 1, -1 do
        local output = parts[i]
        while #output > 0 and not output[1]:match('%S') do table.remove(output, 1) end
        while #output > 0 and not output[#output]:match('%S') do table.remove(output) end
        if #output == 0 then
          return callback('Quarto Markdown: empty formatted block', nil)
        end
        local first, last = unpack(selected[i])
        for row = last, first, -1 do table.remove(result, row) end
        for row = #output, 1, -1 do table.insert(result, first, output[row]) end
      end
      callback(nil, result)
    end)
  end)
end

M.range_args = true
return M
