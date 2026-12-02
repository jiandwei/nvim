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
  preview_style = 'apa',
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
end, { desc = 'Search bibliography files' })
