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
    vim.keymap.set('n', '<leader>qp', '<cmd>QuartoPreview<CR>', { buffer = event.buf, desc = 'Quarto preview' })
    vim.keymap.set('n', '<leader>qc', function() quarto.quartoClosePreview() end, { buffer = event.buf, desc = 'Quarto close preview' })
    vim.keymap.set('n', '<leader>qr', function()
      if vim.fn.executable 'quarto' ~= 1 then
        vim.notify('Install Quarto CLI and add it to PATH', vim.log.levels.WARN)
        return
      end
      vim.cmd.write()
      vim.cmd.split()
      vim.fn.jobstart({ 'quarto', 'render', vim.api.nvim_buf_get_name(event.buf) }, { term = true })
    end, { buffer = event.buf, desc = 'Quarto render' })
  end,
})
