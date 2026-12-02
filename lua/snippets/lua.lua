local parse = require('luasnip').parser.parse_snippet

return {
  parse({ trig = 'luafun', name = 'Local Lua function' }, [=[local function ${1:name}(${2:args})
  $0
end]=]),
  parse({ trig = 'nmap', name = 'Neovim normal keymap' }, [=[vim.keymap.set('n', '${1:key}', ${2:rhs}, { desc = '${3:description}' })
$0]=]),
  parse({ trig = 'ncmd', name = 'Neovim user command' }, [=[vim.api.nvim_create_user_command('${1:Name}', function()
  $0
end, {})]=]),
}
