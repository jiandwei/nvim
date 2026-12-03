local gh = require 'config.pack'

vim.pack.add {
  gh 'jmbuhr/otter.nvim',
  gh 'quarto-dev/quarto-nvim',
}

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

local function open_browser(target, is_file)
  if in_wsl() and vim.fn.executable 'wslview' == 1 then
    if vim.fn.jobstart({ 'wslview', target }, { detach = true }) > 0 then return end
  elseif in_wsl() and vim.fn.executable 'explorer.exe' == 1 then
    if is_file then
      local result = vim.system({ 'wslpath', '-w', target }, { text = true }):wait()
      if result.code ~= 0 then
        vim.notify('Could not translate HTML path: ' .. target, vim.log.levels.WARN)
        return
      end
      target = vim.trim(result.stdout or '')
    end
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
      open_browser((url:gsub(' ', '%%20')), false)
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

-- Render the actual document to HTML and open only a successfully generated
-- output. Quarto reports paths relative to the input document's directory.
local function render_html()
  if not quarto_ready() then return end
  local input = vim.api.nvim_buf_get_name(0)
  if input == '' then return end
  vim.cmd.write()
  local cwd = vim.fs.dirname(input)
  local output
  local function capture(line)
    local path = line:match('^Output created:%s*(.+)$')
    if path and path:lower():match('%.html?$') then output = path end
  end
  local read, flush = line_reader(capture)
  vim.cmd.split()
  vim.cmd.enew()
  local job = vim.fn.jobstart({ 'quarto', 'render', input, '--to', 'html' }, {
    cwd = cwd,
    term = true,
    on_stdout = read,
    on_exit = function(_, code)
      flush()
      vim.schedule(function()
        if code ~= 0 then
          vim.notify('Quarto render failed; see the terminal output.', vim.log.levels.ERROR)
          return
        end
        if not output then
          vim.notify('Quarto did not report an HTML output file.', vim.log.levels.WARN)
          return
        end
        local path = vim.fs.normalize(output:sub(1, 1) == '/' and output or (cwd .. '/' .. output))
        local stat = vim.uv.fs_stat(path)
        if not stat or stat.type ~= 'file' then
          vim.notify('HTML output not found: ' .. path, vim.log.levels.WARN)
          return
        end
        open_browser(path, true)
      end)
    end,
  })
  if job <= 0 then vim.notify('Could not start Quarto render', vim.log.levels.ERROR) end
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
    vim.api.nvim_buf_create_user_command(event.buf, 'QuartoOpenHTML', render_html, {})
    require('which-key').add { { '<leader>q', group = 'Quarto', buffer = event.buf } }
    vim.keymap.set('n', '<leader>qp', function() preview(false) end, { buffer = event.buf, desc = 'Preview document' })
    vim.keymap.set('n', '<leader>qo', render_html, { buffer = event.buf, desc = 'Render and open HTML' })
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
