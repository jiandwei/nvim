local gh = require 'config.pack'

vim.pack.add {
  gh 'jmbuhr/otter.nvim',
  gh 'quarto-dev/quarto-nvim',
}

vim.filetype.add { extension = { qmd = 'quarto' } }

require('otter').setup {}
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
