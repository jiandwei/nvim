-- Keep the built-in man ftplugin's reference navigation and indent folding.
-- Apply only in manual buffers, after the runtime ftplugin.
vim.opt_local.number = false
vim.opt_local.relativenumber = false
vim.opt_local.signcolumn = 'no'
vim.opt_local.foldcolumn = 'auto:1'
vim.opt_local.foldlevel = 99
vim.opt_local.wrap = true
vim.opt_local.linebreak = true
vim.opt_local.list = false
vim.opt_local.spell = false
vim.opt_local.cursorline = true

vim.keymap.set('n', '<leader>o', 'gO', {
  buffer = true,
  remap = true,
  desc = 'Manual outline',
})

-- Restore local options and the custom map if the filetype changes.
vim.b.undo_ftplugin = ((vim.b.undo_ftplugin and vim.b.undo_ftplugin ~= '') and (vim.b.undo_ftplugin .. ' | ') or '') .. 'setlocal number< relativenumber< signcolumn< foldcolumn< foldlevel< wrap< linebreak< list< spell< cursorline< | silent! nunmap <buffer> <leader>o'
