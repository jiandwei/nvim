-- Automatic pairs
require('nvim-autopairs').setup {}

-- Snippets
local ls = require 'luasnip'
local ft = require 'luasnip.extras.filetype_functions'

ls.setup {
  ft_func = function()
    if vim.bo.filetype == 'quarto' then
      local ok, fts = pcall(ft.from_pos_or_filetype)
      if ok then
        for _, lang in ipairs(fts) do
          if vim.tbl_contains({ 'python', 'r', 'lua', 'yaml' }, lang) then
            return { lang }
          end
        end
      end
      return { 'quarto' }
    end
    return ft.from_filetype()
  end,
  load_ft_func = ft.extend_load_ft {
    quarto = { 'markdown', 'python', 'r', 'lua', 'yaml' },
  },
  update_events = 'TextChanged,TextChangedI',
}

ls.filetype_extend('quarto', { 'markdown' })

vim.keymap.set({ 'i', 's' }, '<C-j>', function()
  if ls.expand_or_jumpable() then ls.expand_or_jump() end
end, { silent = true, desc = 'Expand or jump snippet' })
require('luasnip.loaders.from_vscode').lazy_load()
require('luasnip.loaders.from_lua').lazy_load {
  paths = { vim.fn.stdpath('config') .. '/lua/snippets' },
}

-- Bibliography and citation completion
local global_files = {}
local library = vim.fn.expand '~/Documents/references.bib'
if vim.fn.filereadable(library) == 1 then
  global_files = { library }
end

require('blink-cmp-bibtex').setup {
  filetypes = { 'quarto', 'markdown', 'rmd', 'tex', 'plaintex' },
  search_paths = { 'references.bib', 'bibliography.bib', '*.bib', 'bib/*.bib' },
  root_markers = { '_quarto.yml', '.git', 'texmf.cnf' },
  global_files = global_files,
  files = function(bufnr)
    local name = vim.api.nvim_buf_get_name(bufnr or 0)
    local dir = name ~= '' and vim.fs.dirname(name) or vim.fn.getcwd()
    return vim.fn.glob(dir .. '/*.bib', false, true)
  end,
  preview_style = 'apa',
  -- Explicit triggers: upstream default matchers do not advertise @ or {.
  matchers = {
    ['*'] = {
      pandoc = { trigger_characters = { '@' } },
      latex = { trigger_characters = { '{', ',' } },
    },
  },
  local_bib = {
    enabled = true,
    auto_add = false,
    create_if_missing = false,
    patterns = { 'references.bib', 'bibliography.bib' },
  },
}

vim.keymap.set('n', '<leader>sb', function()
  require('config.search').builtin.find_files {
    find_command = { 'rg', '--files', '-g', '*.bib' },
    prompt_title = 'Project bibliographies',
  }
end, { desc = 'Find bibliography files' })

-- Code completion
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
