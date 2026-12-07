-- Quarto integration and Quarto-specific Markdown formatting.
local M = {}

-- Quarto document support and browser preview
do
  -- Quarto integration and live preview
  vim.filetype.add { extension = { qmd = 'quarto' } }

  require('otter').setup {}

  local quarto = require 'quarto'

  local function in_wsl()
    return vim.env.WSL_DISTRO_NAME ~= nil
      or vim.env.WSL_INTEROP ~= nil
      or vim.uv.os_uname().release:lower():find('microsoft', 1, true) ~= nil
  end

  local function open_browser(target)
    if in_wsl() and vim.fn.executable 'wslview' == 1 then
      if vim.fn.jobstart({ 'wslview', target }, { detach = true }) > 0 then return end
    elseif in_wsl() and vim.fn.executable 'explorer.exe' == 1 then
      if vim.fn.jobstart({ 'explorer.exe', target }, { detach = true }) > 0 then return end
    end
    local _, err = vim.ui.open(target)
    if err then vim.notify(tostring(err), vim.log.levels.WARN) end
  end

  local function quarto_ready()
    if vim.fn.executable 'quarto' == 1 then return true end
    vim.notify('Install Quarto CLI and add it to PATH', vim.log.levels.WARN)
    return false
  end

  -- Quarto's CLI output can contain ANSI formatting and arrive in chunks.
  local function clean_line(line)
    return vim.trim((line:gsub('\27%][^\27\7]*\27\\', ''):gsub('\27%][^\7]*\7', ''):gsub('\27%[[0-?]*[ -/]*[@-~]', ''):gsub('\r', '')))
  end

  local function line_reader(callback)
    local pending = ''
    local function read(_, data)
      if not data or #data == 0 then return end
      pending = pending .. data[1]
      for i = 2, #data do
        callback(clean_line(pending))
        pending = data[i]
      end
    end
    local function flush()
      if pending ~= '' then callback(clean_line(pending)) end
      pending = ''
    end
    return read, flush
  end

  local function preview_buffer(buf)
    if not vim.api.nvim_buf_is_valid(buf) then return nil end
    local ok, term = pcall(vim.api.nvim_buf_get_var, buf, 'quartoOutputBuf')
    if ok and vim.api.nvim_buf_is_valid(term) then return term end
  end

  local function close_preview(buf)
    local term = preview_buffer(buf)
    if term then
      pcall(vim.api.nvim_buf_del_var, buf, 'quartoOutputBuf')
      pcall(vim.api.nvim_buf_delete, term, { force = true })
    end
  end

  -- Always pass the current document, not the project directory. Quarto
  -- resolves the project itself and chooses the correct initial preview page.
  local function preview(no_watch)
    if not quarto_ready() then return end
    local buf = vim.api.nvim_get_current_buf()
    local input = vim.api.nvim_buf_get_name(buf)
    if input == '' then return end
    vim.cmd.write()
    close_preview(buf)
    local cwd = vim.fs.dirname(input)
    local args = { 'quarto', 'preview', input, '--no-browser', '--host', '127.0.0.1' }

    -- Preserve quarto-nvim's render-on-save convention.
    local project = vim.fs.find({ '_quarto.yml', '_quarto.yaml' }, { upward = true, path = cwd })[1]
    local lines = project and vim.fn.readfile(project) or vim.api.nvim_buf_get_lines(buf, 0, 500, false)
    for _, line in ipairs(lines) do
      if line:find('render%-on%-save:%s*false') then no_watch = true break end
    end
    if no_watch then args[#args + 1] = '--no-watch-inputs' end

    local tab = vim.api.nvim_get_current_tabpage()
    vim.cmd.tabnew()
    local term = vim.api.nvim_get_current_buf()
    local opened = false
    local read, flush = line_reader(function(line)
      local url = line:match('^Browse at%s+(https?://.+)$')
      if not url or opened then return end
      opened = true
      vim.schedule(function()
        if preview_buffer(buf) ~= term then return end
        open_browser((url:gsub(' ', '%%20')))
        vim.notify('Quarto preview: ' .. url)
      end)
    end)
    local job = vim.fn.jobstart(args, {
      cwd = cwd,
      term = true,
      on_stdout = read,
      on_exit = function(_, code)
        flush()
        if code ~= 0 and preview_buffer(buf) == term then
          vim.schedule(function() vim.notify('Quarto preview exited with code ' .. code, vim.log.levels.WARN) end)
        end
      end,
    })
    vim.api.nvim_set_current_tabpage(tab)
    if job <= 0 then
      pcall(vim.api.nvim_buf_delete, term, { force = true })
      vim.notify('Could not start Quarto preview', vim.log.levels.ERROR)
      return
    end
    vim.api.nvim_buf_set_var(buf, 'quartoOutputBuf', term)
  end

  quarto.setup {
    closePreviewOnExit = true,
    lspFeatures = {
      enabled = true,
      chunks = 'curly',
      languages = { 'python', 'r', 'lua', 'yaml' },
      diagnostics = { enabled = false },
      completion = { enabled = true },
    },
    codeRunner = { enabled = false },
  }

  vim.api.nvim_create_autocmd('FileType', {
    group = vim.api.nvim_create_augroup('config-quarto', { clear = true }),
    pattern = 'quarto',
    callback = function(event)
      vim.api.nvim_create_autocmd({ 'BufUnload', 'QuitPre' }, {
        buffer = event.buf,
        callback = function() close_preview(event.buf) end,
      })
      vim.api.nvim_buf_create_user_command(event.buf, 'QuartoPreview', function() preview(false) end, {})
      vim.api.nvim_buf_create_user_command(event.buf, 'QuartoPreviewNoWatch', function() preview(true) end, {})
      vim.api.nvim_buf_create_user_command(event.buf, 'QuartoClosePreview', function() close_preview(event.buf) end, {})
      require('which-key').add { { '<leader>q', group = 'Quarto', buffer = event.buf } }
      vim.keymap.set('n', '<leader>qp', function() preview(false) end, { buffer = event.buf, desc = 'Preview document' })
      vim.keymap.set('n', '<leader>qc', function() close_preview(event.buf) end, { buffer = event.buf, desc = 'Close preview' })
      vim.keymap.set('n', '<leader>qr', function()
        if vim.fn.executable 'quarto' ~= 1 then
          vim.notify('Install Quarto CLI and add it to PATH', vim.log.levels.WARN)
          return
        end
        vim.cmd.write()
        vim.cmd.split()
        vim.cmd.enew()
        vim.fn.jobstart({ 'quarto', 'render', vim.api.nvim_buf_get_name(event.buf) }, { term = true })
      end, { buffer = event.buf, desc = 'Render document' })
    end,
  })
end

-- Instantiate the custom formatter only on its first invocation.
local formatter
local function create_formatter()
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
end

function M.formatter()
  if not formatter then formatter = create_formatter() end
  return formatter
end

-- Offline Blink source for front matter. It does not depend on a running
-- YAML language server or an injection tree for an unfinished YAML document.
-- Reuse the same local schema as yamlls rather than maintaining another list.
local yaml_schema
local function schema()
  if yaml_schema then return yaml_schema end
  local path = vim.fn.stdpath('config') .. '/schemas/quarto.json'
  local ok, data = pcall(function()
    return vim.json.decode(table.concat(vim.fn.readfile(path), '\n'))
  end)
  if ok and type(data) == 'table' then yaml_schema = data end
  return yaml_schema
end

local function front_matter(buf, row)
  if vim.bo[buf].filetype ~= 'quarto' or row <= 1 then return end
  local lines = vim.api.nvim_buf_get_lines(buf, 0, row, false)
  if not lines[1] or not lines[1]:match('^%-%-%-%s*$') then return end
  for i = 2, #lines do
    if lines[i]:match('^%-%-%-%s*$') or lines[i]:match('^%.%.%.%s*$') then return end
  end
  return lines
end

-- Collect properties from the simple JSON Schema combinations used locally.
local function collect_schema(node, root, fields, values, seen)
  if type(node) ~= 'table' or seen[node] then return end
  seen[node] = true
  if node['$ref'] then
    local name = node['$ref']:match('^#/definitions/(.+)$')
    if name then collect_schema(root.definitions[name], root, fields, values, seen) end
  end
  for key, value in pairs(node.properties or {}) do fields[key] = value end
  for _, value in ipairs(node.enum or {}) do values[#values + 1] = value end
  if node.type == 'boolean' then
    values[#values + 1] = true
    values[#values + 1] = false
  end
  for _, group in ipairs({ 'allOf', 'anyOf', 'oneOf' }) do
    for _, child in ipairs(node[group] or {}) do collect_schema(child, root, fields, values, seen) end
  end
end

local function properties(node, root)
  local fields, values = {}, {}
  collect_schema(node, root, fields, values, {})
  return fields, values
end

local function yaml_items(buf, row, col)
  local root = schema()
  local lines = front_matter(buf, row)
  if not root or not lines or not lines[row] then return {} end
  local before = lines[row]:sub(1, col)
  local indent, token = before:match('^( *)([%w_-]*)$')
  local key, space, value
  if not indent then
    indent, key, space, value = before:match('^( *)([%w_-]+):(%s*)([%w_.-]*)$')
    if not indent then return {} end
  end

  -- Walk only block-style mapping parents. Refuse sequence/block scalar
  -- contexts instead of guessing keys in arbitrary YAML text.
  local parents = {}
  for i = 2, row - 1 do
    local line = lines[i]
    if not line:match('^%s*$') and not line:match('^%s*#') then
      local padding, name, rest = line:match('^( *)([%w_-]+):%s*(.*)$')
      local depth = #(line:match('^ *') or '')
      while #parents > 0 and parents[#parents].depth >= depth do table.remove(parents) end
      if name then
        if rest == '' or rest:match('^#') then
          parents[#parents + 1] = { depth = #padding, key = name }
        else
          parents[#parents + 1] = { depth = #padding, scalar = true }
        end
      elseif #parents > 0 then
        parents[#parents + 1] = { depth = depth, scalar = true }
      end
    end
  end
  local node = root
  for _, parent in ipairs(parents) do
    if parent.depth < #indent then
      if parent.scalar then return {} end
      local fields = properties(node, root)
      node = fields[parent.key]
      if not node then return {} end
    end
  end
  local fields = properties(node, root)
  local items, used = {}, {}
  local function add(label, description, text, start, kind)
    if used[label] then return end
    used[label] = true
    items[#items + 1] = {
      label = label,
      kind = kind,
      documentation = description,
      textEdit = {
        newText = text,
        range = {
          start = { line = row - 1, character = start },
          ['end'] = { line = row - 1, character = col },
        },
      },
    }
  end
  if key then
    local field = fields[key]
    if not field then return {} end
    local _, values = properties(field, root)
    if lines[row]:sub(col + 1):match('^%s*$') then
      for _, item in ipairs(values) do
        if type(item) == 'boolean' or type(item) == 'string' or type(item) == 'number' then
          local label = tostring(item)
          add(label, field.description, (space == '' and ' ' or '') .. label, col - #value, vim.lsp.protocol.CompletionItemKind.Value)
        end
      end
    end
  else
    local suffix = lines[row]:sub(col + 1)
    if not suffix:match('^%s*$') and not suffix:match('^%s*:') then return {} end
    for name, field in pairs(fields) do
      add(name, field.description, name .. (suffix:match('^%s*:') and '' or ': '), col - #token, vim.lsp.protocol.CompletionItemKind.Property)
    end
  end
  return items
end

-- Blink loads this constructor only when the Quarto source is requested.
function M.new()
  return {
    enabled = function()
      return vim.bo.filetype == 'quarto'
        and front_matter(vim.api.nvim_get_current_buf(), vim.api.nvim_win_get_cursor(0)[1]) ~= nil
    end,
    get_trigger_characters = function() return { ':', ' ' } end,
    get_completions = function(_, ctx, callback)
      callback({
        items = yaml_items(ctx.bufnr, ctx.cursor[1], ctx.cursor[2]),
        is_incomplete_forward = true,
        is_incomplete_backward = true,
      })
    end,
  }
end

return M
