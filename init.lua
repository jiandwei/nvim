-- Core options, native package management and safe configuration reload.
-- Options and keymaps
do
  -- Editor options
  vim.loader.enable()

  vim.g.mapleader = ' '
  vim.g.maplocalleader = ' '

  vim.g.have_nerd_font = true

  -- Enable Neovim's built-in section folding for man pages.
  vim.g.ft_man_folding_enable = 1

  vim.o.number = true

  vim.o.relativenumber = true

  vim.o.mouse = 'a'

  vim.o.showmode = false

  vim.schedule(function() vim.o.clipboard = 'unnamedplus' end)

  vim.o.breakindent = true

  vim.o.undofile = true

  vim.o.ignorecase = true
  vim.o.smartcase = true

  vim.o.signcolumn = 'yes'

  vim.o.updatetime = 250

  vim.o.timeoutlen = 300

  vim.o.splitright = true
  vim.o.splitbelow = true

  vim.o.list = true
  vim.opt.listchars = { tab = '» ', trail = '·', nbsp = '␣' }

  vim.o.inccommand = 'split'

  vim.o.cursorline = true

  vim.o.scrolloff = 10

  vim.o.confirm = true

  -- Keymaps and diagnostics
  vim.keymap.set('n', '<Esc>', '<cmd>nohlsearch<CR>')
  -- Saving from Insert mode returns to Normal mode.
  vim.keymap.set('n', '<C-s>', '<cmd>write<CR>', { desc = 'Save file' })
  vim.keymap.set('i', '<C-s>', '<Esc><cmd>write<CR>', { desc = 'Save and return to Normal mode' })

  -- Quit the editor safely, prompting for any unsaved buffers.
  vim.keymap.set('n', '<C-q>', '<cmd>confirm qall<CR>', { desc = 'Quit Neovim' })
  vim.keymap.set('i', '<C-q>', '<Esc><cmd>confirm qall<CR>', { desc = 'Quit Neovim' })

  vim.diagnostic.config {
    update_in_insert = false,
    severity_sort = true,
    float = { border = 'rounded', source = 'if_many' },
    underline = { severity = { min = vim.diagnostic.severity.WARN } },

    virtual_text = true, -- Text shows up at the end of the line
    virtual_lines = false, -- Text shows up underneath the line, with virtual lines

    jump = {
      on_jump = function(_, bufnr)
        vim.diagnostic.open_float {
          bufnr = bufnr,
          scope = 'cursor',
          focus = false,
        }
      end,
    },
  }

  vim.keymap.set('n', '<leader>dq', vim.diagnostic.setloclist, { desc = 'Open diagnostic list' })

  vim.keymap.set('t', '<Esc><Esc>', '<C-\\><C-n>', { desc = 'Exit terminal mode' })

  vim.keymap.set('n', '<C-h>', '<C-w><C-h>', { desc = 'Move focus to the left window' })
  vim.keymap.set('n', '<C-l>', '<C-w><C-l>', { desc = 'Move focus to the right window' })
  vim.keymap.set('n', '<C-j>', '<C-w><C-j>', { desc = 'Move focus to the lower window' })
  vim.keymap.set('n', '<C-k>', '<C-w><C-k>', { desc = 'Move focus to the upper window' })

  vim.api.nvim_create_autocmd('TextYankPost', {
    desc = 'Highlight when yanking (copying) text',
    group = vim.api.nvim_create_augroup('kickstart-highlight-yank', { clear = true }),
    callback = function() vim.hl.on_yank() end,
  })
end

-- Native packages and build hooks
do
  local function run_build(name, cmd, cwd)
    local result = vim.system(cmd, { cwd = cwd }):wait()
    if result.code ~= 0 then
      local stderr = result.stderr or ''
      local stdout = result.stdout or ''
      local output = stderr ~= '' and stderr or stdout
      if output == '' then output = 'No output from build command.' end
      vim.notify(('Build failed for %s:\n%s'):format(name, output), vim.log.levels.ERROR)
    end
  end

  vim.api.nvim_create_autocmd('PackChanged', {
    callback = function(ev)
      local name = ev.data.spec.name
      local kind = ev.data.kind
      if kind ~= 'install' and kind ~= 'update' then return end

      if name == 'telescope-fzf-native.nvim' and vim.fn.executable 'make' == 1 then
        run_build(name, { 'make' }, ev.data.path)
        return
      end

      if name == 'LuaSnip' then
        if vim.fn.has 'win32' ~= 1 and vim.fn.executable 'make' == 1 then run_build(name, { 'make', 'install_jsregexp' }, ev.data.path) end
        return
      end

      if name == 'nvim-treesitter' then
        if not ev.data.active then vim.cmd.packadd 'nvim-treesitter' end
        vim.cmd 'TSUpdate'
        return
      end
    end,
  })

  local function gh(repo) return 'https://github.com/' .. repo end

  -- Register the default plugin set in a single call. Dependencies come first;
  -- plugin configuration is kept in the corresponding feature modules.
  local plugins = {
    gh 'nvim-lua/plenary.nvim',
    gh 'NMAC427/guess-indent.nvim',
    gh 'folke/tokyonight.nvim',
    gh 'folke/todo-comments.nvim',
    gh 'nvim-mini/mini.nvim',
    gh 'folke/which-key.nvim',
    gh 'nvim-telescope/telescope.nvim',
    gh 'nvim-telescope/telescope-ui-select.nvim',
    gh 'lewis6991/gitsigns.nvim',
    gh 'tpope/vim-fugitive',
    gh 'j-hui/fidget.nvim',
    gh 'neovim/nvim-lspconfig',
    gh 'stevearc/conform.nvim',
    gh 'windwp/nvim-autopairs',
    { src = gh 'L3MON4D3/LuaSnip', version = vim.version.range '2.*' },
    gh 'rafamadriz/friendly-snippets',
    gh 'krissen/blink-cmp-bibtex',
    { src = gh 'saghen/blink.cmp', version = vim.version.range '1.*' },
    { src = gh 'nvim-treesitter/nvim-treesitter', version = 'main' },
    gh 'jmbuhr/otter.nvim',
    gh 'quarto-dev/quarto-nvim',
    gh 'Vigemus/iron.nvim',
  }
  if vim.fn.executable 'make' == 1 then plugins[#plugins + 1] = gh 'nvim-telescope/telescope-fzf-native.nvim' end
  -- Keep every plugin registered for native updates, but do not add the
  -- deferred plugins to runtimepath until their feature is actually used.
  local deferred = {
    ['iron.nvim'] = true,
    ['conform.nvim'] = true,
    ['fidget.nvim'] = true,
    ['gitsigns.nvim'] = true,
    ['telescope.nvim'] = true,
    ['telescope-ui-select.nvim'] = true,
    ['telescope-fzf-native.nvim'] = true,
    ['LuaSnip'] = true,
    ['friendly-snippets'] = true,
    ['nvim-autopairs'] = true,
    ['blink-cmp-bibtex'] = true,
  }
  vim.pack.add(plugins, {
    load = function(plug)
      if not deferred[plug.spec.name] then vim.cmd.packadd { args = { plug.spec.name }, bang = vim.v.vim_did_init == 0 } end
    end,
  })
end

-- Register reload monitoring after the remaining configuration is loaded.
local function setup_reload()
  -- Reload configuration by restarting the editor, never by re-running init.lua
  -- in a live instance (which would duplicate plugins, LSP clients and timers).
  local api, uv = vim.api, vim.uv
  local root = vim.fn.stdpath 'config'
  local interval = 3000
  local timer
  local baseline, candidate
  local notice
  local restarting = false
  local directories = { 'lua', 'after', 'ftplugin', 'plugin', 'lsp', 'queries' }

  local function snapshot()
    local files = {}
    local function record(path)
      local stat = uv.fs_stat(path)
      if stat and stat.type == 'file' then
        files[path] = table.concat({ stat.ino, stat.size, stat.mtime.sec, stat.mtime.nsec, stat.ctime.sec, stat.ctime.nsec }, ':')
      end
    end
    local function scan(dir)
      local handle = uv.fs_scandir(dir)
      if not handle then return end
      while true do
        local name, kind = uv.fs_scandir_next(handle)
        if not name then break end
        local path = vim.fs.joinpath(dir, name)
        if kind == 'directory' then
          scan(path)
        elseif (kind == 'file' or kind == 'link') and name:match '%.%w+$' then
          local ext = name:match '%.(%w+)$'
          if ext == 'lua' or ext == 'vim' or ext == 'scm' then record(path) end
        end
      end
    end
    record(vim.fs.joinpath(root, 'init.lua'))
    record(vim.fs.joinpath(root, 'init.vim'))
    for _, dir in ipairs(directories) do
      scan(vim.fs.joinpath(root, dir))
    end
    return files
  end

  local function notify_once(message, level)
    if notice == message then return end
    notice = message
    vim.notify(message, level or vim.log.levels.INFO, { title = 'Config reload' })
  end

  local function blocked()
    if vim.fn.exists ':restart' ~= 2 or vim.fn.has 'nvim-0.12.5' ~= 1 then
      return 'Configuration changed; restart Neovim manually (automatic session restart requires 0.12.5+)'
    end
    if #api.nvim_list_uis() ~= 1 then return 'Configuration changed; restart manually in a multi-UI or headless session' end
    for _, buf in ipairs(api.nvim_list_bufs()) do
      if vim.bo[buf].modified then return 'Configuration changed; save unsaved buffers before automatic reload' end
      -- Even completed terminals may contain results the user wants to retain.
      if vim.bo[buf].buftype == 'terminal' then return 'Configuration changed; close and wipe terminal buffers before automatic reload' end
    end
  end

  local function check()
    if restarting or vim.v.dying ~= 0 then return end
    local current = snapshot()
    if vim.deep_equal(current, baseline) then
      candidate, notice = nil, nil
      return
    end
    -- Require two matching snapshots so a multi-file git pull is not interrupted.
    if not vim.deep_equal(current, candidate) then
      candidate, notice = current, nil
      return
    end
    if api.nvim_get_mode().mode ~= 'n' or vim.fn.pumvisible() == 1 or vim.fn.getcmdwintype() ~= '' or vim.fn.reg_executing() ~= '' then return end
    local reason = blocked()
    if reason then
      notify_once(reason, vim.log.levels.WARN)
      return
    end
    if api.nvim_win_get_config(0).relative ~= '' then return end

    -- Parse changed Lua files without executing them in the current process.
    for path, signature in pairs(current) do
      if baseline[path] ~= signature and path:sub(-4) == '.lua' then
        local chunk, err = loadfile(path)
        if not chunk then
          notify_once('Configuration has a Lua syntax error; reload postponed: ' .. tostring(err), vim.log.levels.ERROR)
          return
        end
      end
    end

    restarting = true
    -- Do not restore stale options/mappings or replay a terminal command.
    local sessionoptions = vim.o.sessionoptions
    vim.opt.sessionoptions:remove { 'options', 'localoptions', 'terminal' }
    local ok, err = pcall(vim.cmd, 'restart')
    if not ok then
      vim.o.sessionoptions = sessionoptions
      restarting = false
      -- Avoid retrying a failed restart on every timer tick.
      baseline, candidate = current, nil
      notify_once('Automatic restart failed; restart manually: ' .. tostring(err), vim.log.levels.ERROR)
    end
  end

  local group = api.nvim_create_augroup('config-auto-reload', { clear = true })
  api.nvim_create_autocmd('VimEnter', {
    group = group,
    once = true,
    callback = function()
      baseline = snapshot()
      if #api.nvim_list_uis() == 0 then return end
      timer = assert(uv.new_timer())
      timer:start(interval, interval, vim.schedule_wrap(check))
    end,
  })
  api.nvim_create_autocmd('VimLeavePre', {
    group = group,
    callback = function()
      if timer and not timer:is_closing() then
        timer:stop()
        timer:close()
      end
    end,
  })
end

-- Feature modules: retain the original initialization order.
require 'config.ui'
local development = require 'config.development'
require 'config.execution'
development.setup_editing()
require 'config.writing'
setup_reload()
