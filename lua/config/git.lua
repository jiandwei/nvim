local gh = require 'config.pack'

vim.pack.add { gh 'lewis6991/gitsigns.nvim' }
local gitsigns = require 'gitsigns'
gitsigns.setup {
  signs = {
    add = { text = '+' }, ---@diagnostic disable-line: missing-fields
    change = { text = '~' }, ---@diagnostic disable-line: missing-fields
    delete = { text = '_' }, ---@diagnostic disable-line: missing-fields
    topdelete = { text = '‾' }, ---@diagnostic disable-line: missing-fields
    changedelete = { text = '~' }, ---@diagnostic disable-line: missing-fields
  },
  on_attach = function(bufnr)
    vim.keymap.set('n', ']c', function()
      if vim.wo.diff then
        vim.cmd.normal { ']c', bang = true }
      else
        gitsigns.nav_hunk 'next'
      end
    end, { desc = 'Next Git change', buffer = bufnr })

    vim.keymap.set('n', '[c', function()
      if vim.wo.diff then
        vim.cmd.normal { '[c', bang = true }
      else
        gitsigns.nav_hunk 'prev'
      end
    end, { desc = 'Previous Git change', buffer = bufnr })

    vim.keymap.set('v', '<leader>hs', function() gitsigns.stage_hunk { vim.fn.line '.', vim.fn.line 'v' } end, { desc = 'Stage hunk', buffer = bufnr })
    vim.keymap.set('v', '<leader>hr', function() gitsigns.reset_hunk { vim.fn.line '.', vim.fn.line 'v' } end, { desc = 'Reset hunk', buffer = bufnr })
    vim.keymap.set('n', '<leader>hs', gitsigns.stage_hunk, { desc = 'Stage hunk', buffer = bufnr })
    vim.keymap.set('n', '<leader>hr', gitsigns.reset_hunk, { desc = 'Reset hunk', buffer = bufnr })
    vim.keymap.set('n', '<leader>hS', gitsigns.stage_buffer, { desc = 'Stage file', buffer = bufnr })
    vim.keymap.set('n', '<leader>hR', gitsigns.reset_buffer, { desc = 'Reset file', buffer = bufnr })
    vim.keymap.set('n', '<leader>hp', gitsigns.preview_hunk, { desc = 'Preview hunk', buffer = bufnr })
    vim.keymap.set('n', '<leader>hi', gitsigns.preview_hunk_inline, { desc = 'Preview hunk inline', buffer = bufnr })
    vim.keymap.set('n', '<leader>hb', function() gitsigns.blame_line { full = true } end, { desc = 'Blame line', buffer = bufnr })
    vim.keymap.set('n', '<leader>hd', gitsigns.diffthis, { desc = 'Diff against index', buffer = bufnr })
    vim.keymap.set('n', '<leader>hD', function() gitsigns.diffthis 'HEAD' end, { desc = 'Diff against HEAD', buffer = bufnr })
    vim.keymap.set('n', '<leader>hQ', function() gitsigns.setqflist 'all' end, { desc = 'List repository hunks', buffer = bufnr })
    vim.keymap.set('n', '<leader>hq', gitsigns.setqflist, { desc = 'List file hunks', buffer = bufnr })
    vim.keymap.set('n', '<leader>tb', gitsigns.toggle_current_line_blame, { desc = 'Toggle line blame', buffer = bufnr })
    vim.keymap.set('n', '<leader>tw', gitsigns.toggle_word_diff, { desc = 'Toggle word diff', buffer = bufnr })
    vim.keymap.set({ 'o', 'x' }, 'ih', gitsigns.select_hunk, { desc = 'Select hunk', buffer = bufnr })
  end,
}

vim.pack.add { gh 'tpope/vim-fugitive' }

local map = vim.keymap.set
map('n', '<leader>gg', '<cmd>Git<CR>', { desc = 'Open status' })
map('n', '<leader>gc', '<cmd>Git commit<CR>', { desc = 'Commit changes' })
map('n', '<leader>gp', '<cmd>Git push<CR>', { desc = 'Push changes' })
map('n', '<leader>gP', '<cmd>Git pull --ff-only<CR>', { desc = 'Pull (fast-forward only)' })
map('n', '<leader>gd', '<cmd>Gdiffsplit<CR>', { desc = 'Diff against index' })

local builtin = require 'telescope.builtin'
map('n', '<leader>gf', builtin.git_files, { desc = 'Find tracked files' })
map('n', '<leader>gs', builtin.git_status, { desc = 'Find changed files' })
map('n', '<leader>gb', builtin.git_branches, { desc = 'Find branches' })
map('n', '<leader>gl', builtin.git_commits, { desc = 'Find commits' })
map('n', '<leader>gL', builtin.git_bcommits, { desc = 'Find file commits' })
map('n', '<leader>gt', builtin.git_stash, { desc = 'Find stashes' })
