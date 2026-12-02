local gh = require 'config.pack'

vim.pack.add { gh 'stevearc/conform.nvim' }
require('conform').setup {
  notify_on_error = true,
  format_on_save = function(bufnr)
    local filetype = vim.bo[bufnr].filetype
    local conform = require 'conform'
    if conform.formatters_by_ft[filetype] then
      return { timeout_ms = filetype == 'quarto' and 5000 or 2000 }
    end
    if filetype == 'tex' or filetype == 'plaintex' then
      return { timeout_ms = 2000 }
    end
  end,
  default_format_opts = {
    lsp_format = 'fallback',
  },
  formatters_by_ft = {
    lua = { 'stylua' },
    python = { 'ruff_format' },
    r = { 'arity' },
    c = { 'clang-format' },
    cpp = { 'clang-format' },
    go = { 'gofmt' },
    rust = { 'rustfmt' },
    javascript = { 'prettier' },
    javascriptreact = { 'prettier' },
    typescript = { 'prettier' },
    typescriptreact = { 'prettier' },
    json = { 'prettier' },
    html = { 'prettier' },
    css = { 'prettier' },
    yaml = { 'prettier' },
    markdown = { 'prettier' },
    quarto = { 'injected', 'prettier' },
    sh = { 'shfmt' },
    cmake = { 'cmake_format' },
  },
  formatters = {
    injected = {
      options = {
        lang_to_ext = { r = 'R', yaml = 'yaml' },
      },
    },
    prettier = {
      options = { ft_parsers = { quarto = 'markdown' } },
      prepend_args = function(_, ctx)
        if vim.bo[ctx.buf].filetype == 'quarto' then
          return { '--embedded-language-formatting', 'off', '--prose-wrap', 'preserve' }
        end
        return {}
      end,
    },
    arity = {
      command = 'arity',
      args = { 'format', '--stdin-filename', '$FILENAME', '-' },
      stdin = true,
    },
  },
}

vim.keymap.set({ 'n', 'v' }, '<leader>f', function() require('conform').format { async = true } end, { desc = '[F]ormat buffer' })
