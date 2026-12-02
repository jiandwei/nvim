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

-- Quarto keeps its terminal buffer in this variable.
local function preview_buffer(buf)
  if not vim.api.nvim_buf_is_valid(buf) then return nil end
  local ok, term = pcall(vim.api.nvim_buf_get_var, buf, 'quartoOutputBuf')
  if ok and vim.api.nvim_buf_is_valid(term) then return term end
end

local function preview_log(buf)
  local term = preview_buffer(buf)
  if not term then
    vim.notify('No Quarto preview log. Start a preview first.', vim.log.levels.WARN)
    return
  end
  local wins = vim.fn.win_findbuf(term)
  if #wins > 0 then
    vim.api.nvim_set_current_win(wins[1])
  else
    vim.cmd.split()
    vim.api.nvim_win_set_buf(0, term)
  end
end

-- Start the Quarto server without its Linux browser launcher, then hand
-- the actual URL reported by the server to the Windows default browser.
local function preview()
  if vim.fn.executable 'quarto' ~= 1 then
    vim.notify('Install Quarto CLI and add it to PATH', vim.log.levels.WARN)
    return
  end
  local buf = vim.api.nvim_get_current_buf()
  local wsl = vim.env.WSL_DISTRO_NAME ~= nil
    or vim.env.WSL_INTEROP ~= nil
    or vim.uv.os_uname().release:lower():find('microsoft', 1, true) ~= nil
  if not wsl then return quarto.quartoPreview() end
  if vim.fn.executable 'explorer.exe' ~= 1 then
    vim.notify('Windows interop unavailable; check explorer.exe in WSL PATH', vim.log.levels.WARN)
    return quarto.quartoPreview()
  end

  -- Close the previous server before starting a new preview.
  quarto.quartoClosePreview()
  quarto.quartoPreview { args = '--no-browser --host 127.0.0.1' }
  local term = preview_buffer(buf)
  if not term then return end
  local job = vim.bo[term].channel
  local attempts = 0

  local function check_url()
    if preview_buffer(buf) ~= term or not vim.api.nvim_buf_is_loaded(term) then return end
    local count = vim.api.nvim_buf_line_count(term)
    local lines = vim.api.nvim_buf_get_lines(term, math.max(0, count - 150), count, false)
    for _, line in ipairs(lines) do
      local url = line:match('Browse at%s+(https?://%S+)')
      if url then
        local id = vim.fn.jobstart({ 'explorer.exe', url }, { detach = true })
        if id <= 0 then
          vim.notify('Could not start Windows browser: ' .. url, vim.log.levels.WARN)
        else
          vim.notify('Quarto preview: ' .. url)
        end
        return
      end
    end
    if job <= 0 or vim.fn.jobwait({ job }, 0)[1] ~= -1 then
      vim.notify('Quarto preview stopped before reporting a URL. See <leader>ql for the full log.', vim.log.levels.WARN)
      return
    end
    attempts = attempts + 1
    if attempts < 1200 then
      vim.defer_fn(check_url, 250)
    else
      vim.notify('Quarto preview URL not found yet. Check <leader>ql for the full log.', vim.log.levels.WARN)
    end
  end
  vim.defer_fn(check_url, 250)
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
    require('which-key').add { { '<leader>q', group = 'Quarto', buffer = event.buf } }
    vim.keymap.set('n', '<leader>qp', preview, { buffer = event.buf, desc = 'Preview document' })
    vim.keymap.set('n', '<leader>ql', function() preview_log(event.buf) end, { buffer = event.buf, desc = 'Show preview log' })
    vim.keymap.set('n', '<leader>qc', function() quarto.quartoClosePreview() end, { buffer = event.buf, desc = 'Close preview' })
    vim.keymap.set('n', '<leader>qr', function()
      if vim.fn.executable 'quarto' ~= 1 then
        vim.notify('Install Quarto CLI and add it to PATH', vim.log.levels.WARN)
        return
      end
      vim.cmd.write()
      vim.cmd.split()
      vim.fn.jobstart({ 'quarto', 'render', vim.api.nvim_buf_get_name(event.buf) }, { term = true })
    end, { buffer = event.buf, desc = 'Render document' })
  end,
})
