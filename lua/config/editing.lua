-- Load editing helpers only when a file is opened or editing begins.
local group = vim.api.nvim_create_augroup('config-editing-on-demand', { clear = true })
local helpers_ready = false
local function ensure_helpers()
  if helpers_ready then return end
  vim.cmd.packadd 'friendly-snippets'
  vim.cmd.packadd 'LuaSnip'
  vim.cmd.packadd 'nvim-autopairs'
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
  helpers_ready = true
end

-- BufReadPre runs before filetype detection and the first LSP attaches.
-- FileType covers unnamed buffers and manual filetype changes; InsertEnter
-- covers editing a new, unnamed buffer.
vim.api.nvim_create_autocmd({ 'BufReadPre', 'BufNewFile', 'FileType', 'InsertEnter' }, {
  group = group,
  callback = function(event)
    if vim.bo[event.buf].buftype == '' then ensure_helpers() end
  end,
})

-- Keep direct LuaSnip commands available before loading the plugin.
for _, name in ipairs { 'LuaSnipListAvailable', 'LuaSnipUnlinkCurrent' } do
  vim.api.nvim_create_user_command(name, function()
    ensure_helpers()
    vim.cmd(name)
  end, {})
end

local citation_filetypes = { 'quarto', 'markdown', 'rmd', 'tex', 'plaintex' }
local bibtex_ready = false
local function ensure_bibtex()
  if bibtex_ready then return end
  vim.cmd.packadd 'blink-cmp-bibtex'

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
  bibtex_ready = true
end

vim.api.nvim_create_autocmd('FileType', {
  group = group,
  pattern = citation_filetypes,
  callback = ensure_bibtex,
})

vim.api.nvim_create_user_command('BibTeXCopyToLocal', function(opts)
  ensure_bibtex()
  require('blink-cmp-bibtex').copy_to_local_bib(opts.args ~= '' and opts.args or nil)
end, { nargs = '?', desc = 'Copy a BibTeX entry to the local bib file' })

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
    default = function()
      local sources = { 'lsp', 'path', 'snippets' }
      if vim.tbl_contains(citation_filetypes, vim.bo.filetype) then
        ensure_bibtex()
        sources[#sources + 1] = 'bibtex'
      end
      return sources
    end,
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
