-- Quarto integration and live preview
vim.filetype.add { extension = { qmd = 'quarto' } }

require('otter').setup {}

vim.api.nvim_create_autocmd('DiagnosticChanged', {
  group = vim.api.nvim_create_augroup('config-quarto-diagnostics', { clear = true }),
  callback = function(event)
    local buf = event.buf
    if vim.bo[buf].filetype ~= 'quarto' then return end
    local ns = vim.api.nvim_get_namespaces()['otter-lang-r']
    if not ns then return end
    local function keep(diagnostic)
      return diagnostic.message ~= 'Remove trailing blank lines.'
    end
    local diagnostics = vim.diagnostic.get(buf, { namespace = ns })
    if #vim.tbl_filter(keep, diagnostics) == #diagnostics then return end
    -- Otter's R shadow buffer pads non-R regions with blank lines.
    vim.schedule(function()
      if not vim.api.nvim_buf_is_valid(buf) or vim.bo[buf].filetype ~= 'quarto' then return end
      local current = vim.diagnostic.get(buf, { namespace = ns })
      local filtered = vim.tbl_filter(keep, current)
      if #filtered ~= #current then
        vim.diagnostic.set(ns, buf, filtered)
      end
    end)
  end,
})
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
    diagnostics = { enabled = true, triggers = { 'BufWritePost' } },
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

-- Markdown and Quarto inline rendering
-- The plugin supplies section numbers from the Markdown syntax tree. Keep
-- them virtual so editing, saving and exporting never duplicate numbering.
local function heading_number(ctx)
  if ctx.sections and #ctx.sections == ctx.level then
    return table.concat(ctx.sections, '.') .. ' '
  end
  -- Keep the heading level visible if the parser cannot supply a section.
  return string.rep('#', ctx.level) .. ' '
end

local render_markdown_config = {
  enabled = true,
  file_types = { 'markdown', 'quarto', 'rmd' },
  render_modes = { 'n', 'c', 't' },
  debounce = 100,
  max_file_size = 2.0,
  nested = false,
  anti_conceal = { enabled = true, above = 0, below = 0 },
  heading = {
    sign = false,
    atx = true,
    -- Standalone '=' in display math can be parsed as a Setext heading.
    setext = false,
    width = 'full',
    icons = heading_number,
    position = 'inline',
  },
  code = {
    sign = false,
    style = 'full',
    width = 'full',
    conceal_delimiters = false,
    language_icon = vim.g.have_nerd_font == true,
    border = 'none',
  },
  bullet = { icons = { '●', '○', '◆', '◇' } },
  pipe_table = { preset = 'round', cell = 'padded' },
  quote = { icon = '▋' },
  dash = { icon = '─' },
  -- Keep LaTeX math as source without external conversion tools.
  latex = { enabled = false },
  -- Keep citation text and document paths visible in Quarto and R Markdown.
  link = { enabled = false },
  -- Preserve YAML metadata and avoid concealing arbitrary document text.
  document = { enabled = false },
  -- Do not start another LSP for Markdown completion.
  completions = { lsp = { enabled = false } },
  -- Ordinary Markdown can use a richer reading view without hiding
  -- Quarto execution fences or citation paths in .qmd documents.
  overrides = {
    filetype = {
      markdown = {
        heading = { border = true, border_virtual = true },
        code = {
          conceal_delimiters = true,
          border = 'thin',
          language = true,
          language_name = true,
          language_info = true,
        },
        pipe_table = { grid = true },
        link = { enabled = true },
        checkbox = { enabled = true },
      },
    },
  },
}

-- Add the plugin to runtimepath first, then configure it before its
-- plugin script attaches to the current buffer. Keep the Lua callback
-- local instead of passing it through vim.g's Vim variable interface.
local markdown_ready = false
local function ensure_markdown()
  if markdown_ready then return end
  vim.cmd.packadd { 'render-markdown.nvim', bang = true }
  require('render-markdown').setup(render_markdown_config)
  vim.cmd.packadd 'render-markdown.nvim'
  markdown_ready = true
end

vim.api.nvim_create_autocmd('FileType', {
  group = vim.api.nvim_create_augroup('config-markdown-render', { clear = true }),
  pattern = { 'markdown', 'quarto', 'rmd' },
  callback = ensure_markdown,
})

-- Retain the command when invoked before opening a Markdown document.
vim.api.nvim_create_user_command('RenderMarkdown', function(opts)
  ensure_markdown()
  require('render-markdown.core.command').command(opts)
end, {
  nargs = '*',
  complete = function(arglead)
    return vim.tbl_filter(function(name) return vim.startswith(name, arglead) end, {
      'enable', 'disable', 'toggle', 'preview', 'set', 'set_buf',
    })
  end,
})

-- Preview is separate from automatic inline rendering.
vim.api.nvim_create_autocmd('FileType', {
  group = vim.api.nvim_create_augroup('config-markdown-preview', { clear = true }),
  pattern = 'markdown',
  callback = function(event)
    require('which-key').add { { '<leader>m', group = 'Markdown', buffer = event.buf } }
    vim.keymap.set('n', '<leader>mp', '<cmd>RenderMarkdown preview<CR>', {
      buffer = event.buf,
      desc = 'Preview document',
    })
  end,
})
