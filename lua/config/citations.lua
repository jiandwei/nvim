local gh = require 'config.pack'

vim.pack.add { gh 'krissen/blink-cmp-bibtex' }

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
  require('telescope.builtin').find_files {
    find_command = { 'rg', '--files', '-g', '*.bib' },
    prompt_title = 'Project bibliographies',
  }
end, { desc = 'Find bibliography files' })
