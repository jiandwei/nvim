local gh = require 'config.pack'

vim.pack.add {
  { src = gh 'L3MON4D3/LuaSnip', version = vim.version.range '2.*' },
  gh 'rafamadriz/friendly-snippets',
}

local ls = require 'luasnip'
local ft = require 'luasnip.extras.filetype_functions'

ls.setup {
  ft_func = function()
    if vim.bo.filetype == 'quarto' then
      return ft.from_pos_or_filetype()
    end
    return ft.from_filetype()
  end,
  load_ft_func = ft.extend_load_ft {
    quarto = { 'markdown', 'python', 'r', 'lua', 'yaml' },
  },
  update_events = 'TextChanged,TextChangedI',
}

ls.filetype_extend('quarto', { 'markdown' })
require('luasnip.loaders.from_vscode').lazy_load()
require('luasnip.loaders.from_lua').lazy_load {
  paths = { vim.fn.stdpath('config') .. '/lua/snippets' },
}
