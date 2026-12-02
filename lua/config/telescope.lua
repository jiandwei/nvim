local gh = require 'config.pack'

---@type (string | vim.pack.Spec)[]
local telescope_plugins = {
  gh 'nvim-lua/plenary.nvim',
  gh 'nvim-telescope/telescope.nvim',
  gh 'nvim-telescope/telescope-ui-select.nvim',
}
if vim.fn.executable 'make' == 1 then table.insert(telescope_plugins, gh 'nvim-telescope/telescope-fzf-native.nvim') end

vim.pack.add(telescope_plugins)

require('telescope').setup {
  extensions = {
    ['ui-select'] = { require('telescope.themes').get_dropdown() },
  },
}

pcall(require('telescope').load_extension, 'fzf')
pcall(require('telescope').load_extension, 'ui-select')

local builtin = require 'telescope.builtin'
vim.keymap.set('n', '<leader>sh', builtin.help_tags, { desc = 'Find help' })
vim.keymap.set('n', '<leader>sk', builtin.keymaps, { desc = 'Find keymaps' })
vim.keymap.set('n', '<leader>sf', builtin.find_files, { desc = 'Find files' })
vim.keymap.set('n', '<leader>ss', builtin.builtin, { desc = 'Find pickers' })
vim.keymap.set({ 'n', 'v' }, '<leader>sw', builtin.grep_string, { desc = 'Find current word' })
vim.keymap.set('n', '<leader>sg', builtin.live_grep, { desc = 'Find text' })
vim.keymap.set('n', '<leader>sd', builtin.diagnostics, { desc = 'Find diagnostics' })
vim.keymap.set('n', '<leader>sr', builtin.resume, { desc = 'Resume search' })
vim.keymap.set('n', '<leader>s.', builtin.oldfiles, { desc = 'Find recent files' })
vim.keymap.set('n', '<leader>sc', builtin.commands, { desc = 'Find commands' })
vim.keymap.set('n', '<leader><leader>', builtin.buffers, { desc = 'Find buffers' })

vim.api.nvim_create_autocmd('LspAttach', {
  group = vim.api.nvim_create_augroup('telescope-lsp-attach', { clear = true }),
  callback = function(event)
    local buf = event.buf

    vim.keymap.set('n', 'grr', builtin.lsp_references, { buffer = buf, desc = 'Find references' })

    vim.keymap.set('n', 'gri', builtin.lsp_implementations, { buffer = buf, desc = 'Go to implementation' })

    vim.keymap.set('n', 'grd', builtin.lsp_definitions, { buffer = buf, desc = 'Go to definition' })

    vim.keymap.set('n', 'gO', builtin.lsp_document_symbols, { buffer = buf, desc = 'Find document symbols' })

    vim.keymap.set('n', 'gW', builtin.lsp_dynamic_workspace_symbols, { buffer = buf, desc = 'Find workspace symbols' })

    vim.keymap.set('n', 'grt', builtin.lsp_type_definitions, { buffer = buf, desc = 'Go to type definition' })
  end,
})

vim.keymap.set('n', '<leader>/', function()
  builtin.current_buffer_fuzzy_find(require('telescope.themes').get_dropdown {
    winblend = 10,
    previewer = false,
  })
end, { desc = 'Find in current buffer' })

vim.keymap.set(
  'n',
  '<leader>s/',
  function()
    builtin.live_grep {
      grep_open_files = true,
      prompt_title = 'Live Grep in Open Files',
    }
  end,
  { desc = 'Find in open files' }
)

vim.keymap.set('n', '<leader>sn', function() builtin.find_files { cwd = vim.fn.stdpath 'config', follow = true } end, { desc = 'Find Neovim files' })
