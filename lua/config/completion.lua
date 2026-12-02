local gh = require 'config.pack'

vim.pack.add { { src = gh 'saghen/blink.cmp', version = vim.version.range '1.*' } }
require('blink.cmp').setup {
  keymap = {
    preset = 'default',
    ['<Tab>'] = { 'select_next', 'snippet_forward', 'fallback' },
    ['<S-Tab>'] = { 'select_prev', 'snippet_backward', 'fallback' },
    ['<CR>'] = { 'accept', 'fallback' },
    ['<C-Space>'] = { 'show', 'show_documentation', 'hide_documentation' },
  },

  appearance = {
    nerd_font_variant = 'mono',
  },

  completion = {
    list = { selection = { preselect = true, auto_insert = false } },
    documentation = {
      auto_show = true,
      auto_show_delay_ms = 200,
      window = { border = 'rounded' },
    },
  },

  sources = {
    default = { 'lsp', 'path', 'snippets', 'bibtex' },
    providers = {
      path = {
        score_offset = 120,
        min_keyword_length = 0,
        opts = {
          trailing_slash = true,
          label_trailing_slash = true,
          show_hidden_files_by_default = true,
          ignore_root_slash = false,
          get_cwd = function(ctx)
            local name = vim.api.nvim_buf_get_name(ctx.bufnr)
            if name == '' or vim.bo[ctx.bufnr].buftype ~= '' then
              return vim.fn.getcwd()
            end
            return vim.fs.dirname(name) or vim.fn.getcwd()
          end,
        },
      },
      snippets = { score_offset = 100 },
      bibtex = {
        module = 'blink-cmp-bibtex',
        name = 'BibTeX',
        min_keyword_length = 0,
        score_offset = 200,
        async = false,
        timeout_ms = 1000,
      },
    },
  },

  snippets = { preset = 'luasnip' },

  fuzzy = { implementation = 'lua' },

  signature = { enabled = true },
}
