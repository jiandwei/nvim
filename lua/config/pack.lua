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
  gh 'MeanderingProgrammer/render-markdown.nvim',
  gh 'Vigemus/iron.nvim',
}
if vim.fn.executable 'make' == 1 then
  plugins[#plugins + 1] = gh 'nvim-telescope/telescope-fzf-native.nvim'
end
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
  ['render-markdown.nvim'] = true,
  ['LuaSnip'] = true,
  ['friendly-snippets'] = true,
  ['nvim-autopairs'] = true,
  ['blink-cmp-bibtex'] = true,
}
vim.pack.add(plugins, {
  load = function(plug)
    if not deferred[plug.spec.name] then
      vim.cmd.packadd { args = { plug.spec.name }, bang = vim.v.vim_did_init == 0 }
    end
  end,
})

return gh
