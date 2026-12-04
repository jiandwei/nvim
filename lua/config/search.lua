-- Telescope search and LSP navigation
local telescope_ready = false

local function ensure_telescope()
  if telescope_ready then return end
  vim.cmd.packadd 'telescope.nvim'
  vim.cmd.packadd 'telescope-ui-select.nvim'
  if vim.fn.executable 'make' == 1 then
    vim.cmd.packadd 'telescope-fzf-native.nvim'
  end

  local telescope = require 'telescope'
  telescope.setup {
    extensions = {
      ['ui-select'] = { require('telescope.themes').get_dropdown() },
    },
  }
  pcall(telescope.load_extension, 'fzf')
  pcall(telescope.load_extension, 'ui-select')
  telescope_ready = true
end

-- Keep the normal :Telescope command available even on a fresh session.
-- The plugin replaces this stub with its own command when packadd runs.
vim.api.nvim_create_user_command('Telescope', function(opts)
  ensure_telescope()
  require('telescope.command').load_command(unpack(opts.fargs))
end, {
  nargs = '*',
  complete = function(arglead)
    return vim.tbl_filter(function(name) return vim.startswith(name, arglead) end, {
      'find_files', 'live_grep', 'buffers', 'help_tags', 'man_pages', 'oldfiles', 'git_files', 'diagnostics', 'builtin',
    })
  end,
})

-- Preserve Telescope's LSP code-action picker and other vim.ui.select users.
local original_select = vim.ui.select
local function lazy_select(...)
  ensure_telescope()
  if vim.ui.select == lazy_select then return original_select(...) end
  return vim.ui.select(...)
end
vim.ui.select = lazy_select

local builtin = setmetatable({}, {
  __index = function(_, name)
    return function(...)
      ensure_telescope()
      return require('telescope.builtin')[name](...)
    end
  end,
})
vim.keymap.set('n', '<leader>sh', builtin.help_tags, { desc = 'Find help' })
vim.keymap.set('n', '<leader>sm', function()
  if vim.fn.executable 'man' ~= 1 or vim.fn.executable 'apropos' ~= 1 then
    vim.notify('Install man and apropos (man-db) to search manuals', vim.log.levels.WARN)
    return
  end
  builtin.man_pages { sections = { 'ALL' } }
end, { desc = 'Find man pages' })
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
  ensure_telescope()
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

-- Git integration: defer setup until a named file or an explicit command.
local gitsigns_ready = false
local function ensure_gitsigns()
  if gitsigns_ready then return true end
  if vim.fn.executable 'git' ~= 1 then return false end
  vim.cmd.packadd 'gitsigns.nvim'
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
  gitsigns_ready = true
  return true
end

vim.api.nvim_create_autocmd({ 'BufReadPost', 'BufNewFile', 'BufWritePost' }, {
  group = vim.api.nvim_create_augroup('config-gitsigns-on-demand', { clear = true }),
  callback = function(event)
    if vim.bo[event.buf].buftype == '' and vim.api.nvim_buf_get_name(event.buf) ~= '' then
      ensure_gitsigns()
    end
  end,
})

vim.api.nvim_create_user_command('Gitsigns', function(opts)
  if not ensure_gitsigns() then
    vim.notify('Install git to use Gitsigns', vim.log.levels.WARN)
    return
  end
  local cmd = { args = opts.fargs }
  if opts.range > 0 then cmd.range = { opts.line1, opts.line2 } end
  vim.cmd.Gitsigns(cmd)
end, { nargs = '*', range = true, desc = 'Git signs and hunks' })

local map = vim.keymap.set
map('n', '<leader>gg', '<cmd>Git<CR>', { desc = 'Open status' })
map('n', '<leader>gc', '<cmd>Git commit<CR>', { desc = 'Commit changes' })
map('n', '<leader>gp', '<cmd>Git push<CR>', { desc = 'Push changes' })
map('n', '<leader>gP', '<cmd>Git pull --ff-only<CR>', { desc = 'Pull (fast-forward only)' })
map('n', '<leader>gd', '<cmd>Gdiffsplit<CR>', { desc = 'Diff against index' })

map('n', '<leader>gf', builtin.git_files, { desc = 'Find tracked files' })
map('n', '<leader>gs', builtin.git_status, { desc = 'Find changed files' })
map('n', '<leader>gb', builtin.git_branches, { desc = 'Find branches' })
map('n', '<leader>gl', builtin.git_commits, { desc = 'Find commits' })
map('n', '<leader>gL', builtin.git_bcommits, { desc = 'Find file commits' })
map('n', '<leader>gt', builtin.git_stash, { desc = 'Find stashes' })

return { builtin = builtin }
