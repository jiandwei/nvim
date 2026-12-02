local gh = require 'config.pack'

vim.pack.add { gh 'folke/which-key.nvim' }

local nerd = vim.g.have_nerd_font == true
require('which-key').setup {
  preset = 'modern',
  delay = 0,
  win = {
    border = 'rounded',
    padding = { 1, 2 },
    title = true,
    title_pos = 'center',
    wo = { winblend = 0 },
  },
  layout = { width = { min = 20 }, spacing = 3 },
  sort = { 'group', 'alphanum', 'case', 'mod' },
  icons = {
    mappings = nerd,
    rules = nerd and {} or false,
    group = '+',
    separator = '→',
    keys = nerd and {} or {
      Space = 'Space ', CR = 'Enter ', Esc = 'Esc ', Tab = 'Tab ',
      C = 'Ctrl-', M = 'Alt-', S = 'Shift-', D = 'Super-',
      Up = 'Up ', Down = 'Down ', Left = 'Left ', Right = 'Right ',
      BS = 'Backspace ', NL = 'Enter ',
      ScrollWheelDown = 'Scroll down ', ScrollWheelUp = 'Scroll up ',
      F1 = 'F1 ', F2 = 'F2 ', F3 = 'F3 ', F4 = 'F4 ',
      F5 = 'F5 ', F6 = 'F6 ', F7 = 'F7 ', F8 = 'F8 ',
      F9 = 'F9 ', F10 = 'F10 ', F11 = 'F11 ', F12 = 'F12 ',
    },
  },
  spec = {
    { '<leader>s', group = 'Search', mode = { 'n', 'v' } },
    { '<leader>g', group = 'Git' },
    { '<leader>h', group = 'Git hunks', mode = { 'n', 'v' } },
    { '<leader>t', group = 'Toggle' },
    { '<leader>d', group = 'Diagnostics' },
    { 'gr', group = 'LSP', mode = { 'n', 'x' } },
  },
}

vim.keymap.set('n', '<leader>?', function()
  require('which-key').show { global = false }
end, { desc = 'Show buffer keymaps' })
