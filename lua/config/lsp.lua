local gh = require 'config.pack'

vim.pack.add { gh 'j-hui/fidget.nvim' }
require('fidget').setup {}

vim.api.nvim_create_autocmd('LspAttach', {
  group = vim.api.nvim_create_augroup('kickstart-lsp-attach', { clear = true }),
  callback = function(event)
    local map = function(keys, func, desc, mode)
      mode = mode or 'n'
      vim.keymap.set(mode, keys, func, { buffer = event.buf, desc = desc })
    end

    map('grn', vim.lsp.buf.rename, 'Rename symbol')

    map('gra', vim.lsp.buf.code_action, 'Code action', { 'n', 'x' })

    map('grD', vim.lsp.buf.declaration, 'Go to declaration')

    local client = vim.lsp.get_client_by_id(event.data.client_id)
    if client and client.name == 'texlab' then
      if vim.bo[event.buf].filetype ~= 'bib' then
        require('which-key').add { { '<leader>l', group = 'LaTeX', buffer = event.buf } }
        map('<leader>lb', '<cmd>LspTexlabBuild<CR>', 'Build document')
        map('<leader>lx', '<cmd>LspTexlabCancelBuild<CR>', 'Cancel build')
      end
    end
    if client and client:supports_method('textDocument/documentHighlight', event.buf) then
      local highlight_augroup = vim.api.nvim_create_augroup('kickstart-lsp-highlight', { clear = false })
      vim.api.nvim_create_autocmd({ 'CursorHold', 'CursorHoldI' }, {
        buffer = event.buf,
        group = highlight_augroup,
        callback = vim.lsp.buf.document_highlight,
      })

      vim.api.nvim_create_autocmd({ 'CursorMoved', 'CursorMovedI' }, {
        buffer = event.buf,
        group = highlight_augroup,
        callback = vim.lsp.buf.clear_references,
      })

      vim.api.nvim_create_autocmd('LspDetach', {
        group = vim.api.nvim_create_augroup('kickstart-lsp-detach', { clear = true }),
        callback = function(event2)
          vim.lsp.buf.clear_references()
          vim.api.nvim_clear_autocmds { group = 'kickstart-lsp-highlight', buffer = event2.buf }
        end,
      })
    end

    if client and client:supports_method('textDocument/inlayHint', event.buf) then
      map('<leader>th', function() vim.lsp.inlay_hint.enable(not vim.lsp.inlay_hint.is_enabled { bufnr = event.buf }, { bufnr = event.buf }) end, 'Toggle inlay hints')
    end
  end,
})

---@type table<string, vim.lsp.Config>
local servers = {
  ty = {},
  arity = {
    cmd = { 'arity', 'lsp' },
    filetypes = { 'r' },
    root_markers = { '.arity.toml', 'arity.toml', 'DESCRIPTION', '.git' },
  },
  marksman = {},
  texlab = {
    cmd = { 'texlab' },
    filetypes = { 'tex', 'plaintex', 'bib' },
    settings = {
      texlab = {
        build = {
          executable = 'latexmk',
          args = { '-pdf', '-interaction=nonstopmode', '-synctex=1', '%f' },
          onSave = false,
          forwardSearchAfter = false,
        },
        chktex = {
          onOpenAndSave = vim.fn.executable 'chktex' == 1,
          onEdit = false,
        },
        diagnosticsDelay = 300,
        latexFormatter = 'latexindent',
        latexindent = { modifyLineBreaks = false },
        bibtexFormatter = 'texlab',
        formatterLineLength = 80,
      },
    },
  },
  yamlls = {
    cmd = { 'yaml-language-server', '--stdio' },
    settings = {
      yaml = {
        validate = true,
        completion = true,
        hover = true,
        schemaStore = { enable = true },
      },
    },
  },

  lua_ls = {
    on_init = function(client)
      client.server_capabilities.documentFormattingProvider = false -- Disable formatting (formatting is done by stylua)

      if client.workspace_folders then
        local path = client.workspace_folders[1].name
        if path ~= vim.fn.stdpath 'config' and (vim.uv.fs_stat(path .. '/.luarc.json') or vim.uv.fs_stat(path .. '/.luarc.jsonc')) then return end
      end

      local current_settings = client.config.settings --[[@as lspconfig.settings.lua_ls]]
      client.config.settings.Lua = vim.tbl_deep_extend('force', current_settings.Lua, {
        runtime = {
          version = 'LuaJIT',
          path = { 'lua/?.lua', 'lua/?/init.lua' },
        },
        workspace = {
          checkThirdParty = false,
          library = vim.api.nvim_get_runtime_file('', true),
        },
      })
    end,
    ---@type lspconfig.settings.lua_ls
    settings = {
      Lua = {
        format = { enable = false }, -- Disable formatting (formatting is done by stylua)
      },
    },
  },
}

vim.pack.add { gh 'neovim/nvim-lspconfig' }

-- Enable only manually installed language servers on PATH.
for name, server in pairs(servers) do
  vim.lsp.config(name, server)
  local config = vim.lsp.config[name]
  local cmd = config and config.cmd
  if type(cmd) == 'table' and type(cmd[1]) == 'string' and vim.fn.executable(cmd[1]) == 1 then
    vim.lsp.enable(name)
  end
end
