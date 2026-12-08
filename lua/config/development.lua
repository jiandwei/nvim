-- Language services, formatting, syntax trees, completion and editing.
local M = {}

-- Initialize automatic hover only when the first language server is enabled.
local hover_ready = false
local function ensure_hover()
  if hover_ready then return end
  -- Automatic LSP documentation for both keyboard and mouse navigation.
  -- Share one debounce timer and one owned preview; leave native K unchanged.
  vim.o.mousemoveevent = true

  local api = vim.api
  local delay = 500
  local timer = assert(vim.uv.new_timer())
  local generation = 0
  local source
  local preview

  local function close_preview()
    if preview and api.nvim_win_is_valid(preview) then api.nvim_win_close(preview, true) end
    preview = nil
  end

  local function invalidate()
    generation = generation + 1
    timer:stop()
    close_preview()
    source = nil
  end

  local function normal_mode() return api.nvim_get_mode().mode == 'n' and vim.fn.pumvisible() == 0 end

  local function target(kind)
    if not normal_mode() then return end
    local win = api.nvim_get_current_win()
    local buf = api.nvim_win_get_buf(win)
    if vim.bo[buf].buftype ~= '' or api.nvim_win_get_config(win).relative ~= '' then return end
    local row, col
    if kind == 'mouse' then
      local pos = vim.fn.getmousepos()
      -- Do not switch windows or move the editing cursor on mouse motion.
      if pos.winid ~= win or pos.line < 1 or pos.column < 1 then return end
      row, col = pos.line - 1, pos.column - 1
    else
      local pos = api.nvim_win_get_cursor(win)
      row, col = pos[1] - 1, pos[2]
    end
    if row >= api.nvim_buf_line_count(buf) then return end
    local line = api.nvim_buf_get_lines(buf, row, row + 1, false)[1]
    if not line or col >= #line or line:sub(col + 1, col + 1):match '%s' then return end
    return { win = win, buf = buf, row = row, col = col, line = line, tick = api.nvim_buf_get_changedtick(buf) }
  end

  local function same_target(a, b) return a and b and a.win == b.win and a.buf == b.buf and a.row == b.row and a.col == b.col and a.tick == b.tick end

  local function request_hover(kind, id)
    if id ~= generation then return end
    local pos = target(kind)
    if not pos then return end
    local clients = vim.lsp.get_clients { bufnr = pos.buf, method = 'textDocument/hover' }
    local opened = false
    for _, client in ipairs(clients) do
      local params = {
        textDocument = { uri = vim.uri_from_bufnr(pos.buf) },
        position = {
          line = pos.row,
          character = vim.str_utfindex(pos.line, client.offset_encoding, pos.col, false),
        },
      }
      client:request('textDocument/hover', params, function(err, result)
        if err or not result or not result.contents or opened or id ~= generation then return end
        if not same_target(pos, target(kind)) then return end

        -- Do not replace an existing LSP preview.
        local existing = vim.b[pos.buf].lsp_floating_preview
        if existing and api.nvim_win_is_valid(existing) then return end

        local lines = vim.lsp.util.convert_input_to_markdown_lines(result.contents)
        if #lines == 0 or not table.concat(lines, '\n'):find '%S' then return end
        local ok, _, win = pcall(vim.lsp.util.open_floating_preview, lines, 'markdown', {
          relative = kind == 'mouse' and 'mouse' or 'cursor',
          border = 'rounded',
          focus = false,
          focusable = false,
          max_width = math.max(1, math.min(80, vim.o.columns - 4)),
          max_height = 16,
          close_events = { 'CursorMoved', 'CursorMovedI', 'InsertEnter', 'BufLeave', 'WinLeave' },
        })
        if ok then
          opened = true
          preview = win
        end
      end, pos.buf)
    end
  end

  local function arm(kind)
    invalidate()
    source = kind
    local pos = target(kind)
    if not pos or #vim.lsp.get_clients { bufnr = pos.buf, method = 'textDocument/hover' } == 0 then return end
    local id = generation
    timer:start(
      delay,
      0,
      vim.schedule_wrap(function()
        if id == generation and same_target(pos, target(kind)) then request_hover(kind, id) end
      end)
    )
  end

  vim.keymap.set('n', '<MouseMove>', function() arm 'mouse' end, { silent = true, desc = 'Automatic mouse documentation' })

  local group = api.nvim_create_augroup('config-auto-hover', { clear = true })
  api.nvim_create_autocmd({ 'CursorMoved', 'BufEnter', 'InsertLeave' }, {
    group = group,
    callback = function() arm 'cursor' end,
  })
  -- Also support a buffer whose language server attaches after it was opened.
  api.nvim_create_autocmd('CursorHold', {
    group = group,
    callback = function()
      if not source then arm 'cursor' end
    end,
  })
  api.nvim_create_autocmd('LspAttach', {
    group = group,
    callback = function(event)
      if event.buf == api.nvim_get_current_buf() and source ~= 'mouse' then arm 'cursor' end
    end,
  })
  api.nvim_create_autocmd({ 'InsertEnter', 'BufLeave', 'WinLeave', 'CmdlineEnter', 'TextChanged', 'TextChangedI' }, {
    group = group,
    callback = invalidate,
  })
  api.nvim_create_autocmd('ModeChanged', {
    group = group,
    pattern = 'n:*',
    callback = invalidate,
  })
  api.nvim_create_autocmd('VimLeavePre', {
    group = group,
    callback = function()
      invalidate()
      timer:close()
    end,
  })
  hover_ready = true
end

-- LSP, formatters and Tree-sitter
do
  -- Language servers
  local fidget_ready = false
  local function ensure_fidget()
    if fidget_ready then return end
    vim.cmd.packadd 'fidget.nvim'
    require('fidget').setup {}
    fidget_ready = true
  end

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
          map('<leader>lp', '<cmd>LspTexlabForward<CR>', 'Preview PDF / SyncTeX')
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
        map(
          '<leader>th',
          function() vim.lsp.inlay_hint.enable(not vim.lsp.inlay_hint.is_enabled { bufnr = event.buf }, { bufnr = event.buf }) end,
          'Toggle inlay hints'
        )
      end
    end,
  })

  ---@type table<string, vim.lsp.Config>
  local servers = {
    pyrefly = {},
    -- Keep nvim-lspconfig's Cargo workspace detection and XDG-aware paths.
    rust_analyzer = {},
    arity = {
      cmd = { 'arity', 'lsp' },
      filetypes = { 'r' },
      root_markers = { '.arity.toml', 'arity.toml', 'DESCRIPTION', '.git' },
    },
    marksman = {},
    clangd = {
      cmd = {
        'clangd',
        -- Allow only system GCC-compatible drivers to report target and includes.
        '--query-driver=/usr/bin/gcc,/usr/bin/g++,/usr/bin/cc,/usr/bin/c++,/usr/bin/gcc-*,/usr/bin/g++-*,/usr/bin/*-linux-gnu-gcc,/usr/bin/*-linux-gnu-g++,/usr/bin/*-linux-gnu-gcc-*,/usr/bin/*-linux-gnu-g++-*',
      },
      filetypes = { 'c', 'cpp' },
      root_markers = { 'compile_commands.json', 'compile_flags.txt', '.clangd', '.clang-tidy', '.clang-format', 'CMakeLists.txt', 'configure.ac', '.git' },
      workspace_required = false,
    },
    taplo = {
      cmd = { 'taplo', 'lsp', 'stdio' },
      filetypes = { 'toml' },
      root_markers = { '.taplo.toml', 'taplo.toml', '.git' },
      workspace_required = false,
    },
    texlab = {
      cmd = { 'texlab' },
      before_init = function(_, config)
        -- mkdtemp creates a private directory atomically (mode 0700).
        -- Each Texlab workspace/client has its own auxiliary files, even
        -- when separate projects use identical document names.
        local aux, err = vim.uv.fs_mkdtemp '/tmp/nvim-latex-XXXXXX'
        local build = config.settings.texlab.build
        if not aux then
          -- Never fall back to writing auxiliary files into the project.
          build.executable = 'false'
          vim.notify('Cannot create LaTeX temporary directory: ' .. tostring(err), vim.log.levels.ERROR)
          return
        end
        build.auxDirectory = aux
        build.logDirectory = aux
        build.pdfDirectory = aux
        -- Preview the temporary PDF next to its SyncTeX data. The build
        -- wrapper copies only the successfully compiled PDF to the source directory.
        build.executable = 'sh'
        build.args = { vim.fn.stdpath 'config' .. '/scripts/latex-build.sh', aux, '%f' }
        if vim.fn.executable 'zathura' == 1 then
          config.settings.texlab.forwardSearch = {
            executable = 'zathura',
            args = {
              '--synctex-editor-command',
              'texlab inverse-search -i "%{input}" -l %{line}',
              '--synctex-forward',
              '%l:1:%f',
              '%p',
            },
          }
          build.forwardSearchAfter = true
        end
        -- /tmp is managed by the OS; keep logs and SyncTeX available for the viewer.
      end,
      filetypes = { 'tex', 'plaintex', 'bib' },
      settings = {
        texlab = {
          build = {
            executable = 'latexmk',
            -- The private auxiliary directory is set per client in before_init.
            args = { '-pdf', '-interaction=nonstopmode', '-synctex=1', '%f' },
            pdfDirectory = '.',
            onSave = false,
            forwardSearchAfter = false,
          },
          -- Open the resolved project PDF in the system's default viewer.
          forwardSearch = {
            executable = 'xdg-open',
            args = { '%p' },
          },
          chktex = {
            onOpenAndSave = false, -- Check for chktex only when texlab is needed.
            onEdit = false,
          },
          latexFormatter = 'none', -- LaTeX formatting is handled by Conform and tex-fmt.
          bibtexFormatter = 'texlab',
          formatterLineLength = 80,
        },
      },
    },
    yamlls = {
      cmd = { 'yaml-language-server', '--stdio' },
      root_markers = { '_quarto.yml', '_quarto.yaml', '.git' },
      workspace_required = false,
      settings = {
        yaml = {
          validate = true,
          completion = true,
          hover = true,
          schemaStore = { enable = true },
          -- Otter uses <document>.qmd.otter.yml for front matter.
          -- Keep the schemas local and permissive; unrelated YAML is unchanged.
          schemas = {
            [vim.uri_from_fname(vim.fn.stdpath 'config' .. '/schemas/quarto.json')] = {
              '**/*.qmd.otter.yml',
              '**/*.qmd.otter.yaml',
              '**/_metadata.yml',
              '**/_metadata.yaml',
            },
            [vim.uri_from_fname(vim.fn.stdpath 'config' .. '/schemas/quarto-project.json')] = {
              '**/_quarto.yml',
              '**/_quarto.yaml',
              '**/_quarto-*.yml',
              '**/_quarto-*.yaml',
            },
          },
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

  -- Resolve and enable only the servers needed by the current filetype.
  -- Keep explicit executable names so an empty startup never scans PATH for
  -- every server or resolves every nvim-lspconfig definition.
  local executables = {
    pyrefly = 'pyrefly',
    rust_analyzer = 'rust-analyzer',
    arity = 'arity',
    marksman = 'marksman',
    clangd = 'clangd',
    taplo = 'taplo',
    texlab = 'texlab',
    yamlls = 'yaml-language-server',
    lua_ls = 'lua-language-server',
  }

  local by_filetype = {
    python = { 'pyrefly' },
    rust = { 'rust_analyzer' },
    c = { 'clangd' },
    cpp = { 'clangd' },
    r = { 'arity' },
    markdown = { 'marksman' },
    ['markdown.mdx'] = { 'marksman' },
    tex = { 'texlab' },
    plaintex = { 'texlab' },
    bib = { 'texlab' },
    yaml = { 'yamlls' },
    toml = { 'taplo' },
    ['yaml.docker-compose'] = { 'yamlls' },
    ['yaml.gitlab'] = { 'yamlls' },
    ['yaml.helm-values'] = { 'yamlls' },
    lua = { 'lua_ls' },
    -- Otter creates shadow buffers for these languages inside .qmd files.
    quarto = { 'pyrefly', 'arity', 'lua_ls', 'yamlls' },
  }

  -- Ubuntu may ship versioned clangd binaries without an unversioned alias.
  local function resolve_executable(name)
    if vim.fn.executable(name) == 1 then return name end
    if name ~= 'clangd' then return end
    local best, version = nil, -1
    for _, path in ipairs(vim.fn.glob('/usr/bin/clangd-*', false, true)) do
      local n = tonumber(path:match '/clangd%-(%d+)$')
      if n and n > version and vim.fn.executable(path) == 1 then
        best, version = path, n
      end
    end
    return best
  end

  local configured = {}
  local function enable_servers(filetype)
    local names = by_filetype[filetype]
    if not names then return end
    local ready = {}
    for _, name in ipairs(names) do
      local executable = not configured[name] and resolve_executable(executables[name])
      if executable then
        local server = servers[name]
        if name == 'clangd' then
          server = vim.deepcopy(server)
          server.cmd[1] = executable
        end
        if name == 'texlab' then server.settings.texlab.chktex.onOpenAndSave = vim.fn.executable 'chktex' == 1 end
        vim.lsp.config(name, server)
        ready[#ready + 1] = name
      end
    end
    if #ready == 0 then return end
    ensure_fidget()
    ensure_hover()
    vim.lsp.enable(ready)
    for _, name in ipairs(ready) do
      configured[name] = true
    end
  end

  local lsp_group = vim.api.nvim_create_augroup('config-lsp-on-demand', { clear = true })
  -- Prepare Quarto's embedded language servers before its ftplugin activates
  -- Otter, including when the first document is opened from the command line.
  vim.api.nvim_create_autocmd({ 'BufReadPre', 'BufNewFile' }, {
    group = lsp_group,
    pattern = '*.qmd',
    callback = function() enable_servers 'quarto' end,
  })
  vim.api.nvim_create_autocmd('FileType', {
    group = lsp_group,
    pattern = vim.tbl_keys(by_filetype),
    nested = true,
    callback = function(event)
      if vim.bo[event.buf].buftype ~= '' then return end
      enable_servers(event.match)
    end,
  })

  -- Formatting: load Conform on first save/format request, not at startup.
  local conform_ready = false
  local format_config = {
    notify_on_error = true,
    default_format_opts = {
      lsp_format = 'fallback',
    },
    formatters_by_ft = {
      lua = { 'stylua' },
      tex = { 'tex-fmt', lsp_format = 'never' },
      plaintex = { 'tex-fmt', lsp_format = 'never' },
      python = { 'ruff_format' },
      r = { 'arity' },
      c = { 'clang-format' },
      cpp = { 'clang-format' },
      go = { 'gofmt' },
      rust = { 'rustfmt' },
      javascript = { 'prettier' },
      javascriptreact = { 'prettier' },
      typescript = { 'prettier' },
      typescriptreact = { 'prettier' },
      json = { 'prettier' },
      html = { 'prettier' },
      css = { 'prettier' },
      yaml = { 'prettier' },
      toml = { 'taplo' },
      markdown = { 'prettier' },
      quarto = { 'injected', 'quarto_markdown', lsp_format = 'never' },
      sh = { 'shfmt' },
      cmake = { 'cmake_format' },
    },
    formatters = {
      quarto_markdown = {
        condition = function(...) return require('config.writing').formatter().condition(...) end,
        format = function(...) return require('config.writing').formatter().format(...) end,
        range_args = true,
      },
      injected = {
        options = {
          lang_to_ext = { r = 'R', yaml = 'yaml' },
        },
      },
      arity = {
        command = 'arity',
        args = { 'format', '--stdin-filename', '$FILENAME', '-' },
        stdin = true,
      },
    },
  }

  local function ensure_conform()
    if not conform_ready then
      vim.cmd.packadd 'conform.nvim'
      require('conform').setup(format_config)
      conform_ready = true
    end
    return require 'conform'
  end

  vim.api.nvim_create_autocmd('BufWritePre', {
    group = vim.api.nvim_create_augroup('config-format-on-save', { clear = true }),
    callback = function(event)
      local ft = vim.bo[event.buf].filetype
      if not format_config.formatters_by_ft[ft] and ft ~= 'bib' then return end
      ensure_conform().format {
        bufnr = event.buf,
        timeout_ms = ft == 'quarto' and 20000 or 2000,
        async = false,
      }
    end,
  })

  -- Expose the same command even before a file has been formatted.
  vim.api.nvim_create_user_command('ConformInfo', function()
    ensure_conform()
    require('conform.health').show_window()
  end, { desc = 'Show information about Conform formatters' })

  vim.keymap.set({ 'n', 'v' }, '<leader>f', function() ensure_conform().format { async = true } end, { desc = 'Format buffer' })

  -- Tree-sitter parsers and syntax
  vim.treesitter.language.register('markdown', 'quarto')

  local installing = {}
  local available
  local ts
  local function treesitter()
    if not ts then ts = require 'nvim-treesitter' end
    return ts
  end

  -- Related parsers are needed even without a standalone buffer (injections).
  local related_parsers = {
    markdown = { 'markdown_inline', 'html', 'yaml', 'latex' },
    lua = { 'luadoc' },
    vim = { 'query' },
    quarto = { 'markdown_inline', 'html', 'yaml', 'latex', 'python', 'r', 'lua' },
    rmd = { 'markdown_inline', 'html', 'yaml', 'latex', 'r' },
  }

  -- Native folds are window-local. Start new buffers fully expanded without
  -- resetting folds every time a window is entered.
  vim.o.foldlevelstart = 99

  local function configure_folds(buf, language)
    if not vim.api.nvim_buf_is_valid(buf) or not vim.api.nvim_buf_is_loaded(buf) then return end
    if vim.bo[buf].buftype ~= '' or vim.bo[buf].filetype == '' then return end
    local method = 'indent'
    if language and language ~= '' then
      local query_ok, query = pcall(vim.treesitter.query.get, language, 'folds')
      if query_ok and query then
        local parser_ok, parser = pcall(vim.treesitter.get_parser, buf, language)
        if parser_ok and parser then method = 'expr' end
      end
    end

    for _, win in ipairs(vim.fn.win_findbuf(buf)) do
      -- [0] applies only to this buffer in the window, not future buffers.
      local opts = vim.wo[win][0]
      if not opts.diff then
        if method == 'expr' and opts.foldexpr ~= 'v:lua.vim.treesitter.foldexpr()' then opts.foldexpr = 'v:lua.vim.treesitter.foldexpr()' end
        if opts.foldmethod ~= method then opts.foldmethod = method end
        if opts.foldcolumn ~= 'auto:1' then opts.foldcolumn = 'auto:1' end
      end
    end
  end

  vim.api.nvim_create_autocmd('BufWinEnter', {
    group = vim.api.nvim_create_augroup('config-folding', { clear = true }),
    callback = function(args) configure_folds(args.buf, vim.treesitter.language.get_lang(vim.bo[args.buf].filetype)) end,
  })

  require('which-key').add { { '<leader>z', group = 'Folds' } }
  vim.keymap.set('n', '<leader>zz', 'za', { desc = 'Toggle fold' })
  vim.keymap.set('n', '<leader>zc', 'zM', { desc = 'Close all folds' })
  vim.keymap.set('n', '<leader>zo', 'zR', { desc = 'Open all folds' })

  local function treesitter_try_attach(buf, language)
    if not vim.api.nvim_buf_is_valid(buf) or not vim.api.nvim_buf_is_loaded(buf) then return false end
    if vim.treesitter.language.get_lang(vim.bo[buf].filetype) ~= language then return false end
    local ok, attached = pcall(vim.treesitter.language.add, language)
    if not ok or not attached then return false end

    local started = pcall(vim.treesitter.start, buf, language)
    if not started then return false end
    local query_ok, query = pcall(vim.treesitter.query.get, language, 'indents')
    if query_ok and query then vim.bo[buf].indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()" end
    -- Also refresh folds when an asynchronously installed parser becomes ready.
    configure_folds(buf, language)
    return true
  end

  local function install_missing(languages)
    local missing = {}
    for _, lang in ipairs(languages) do
      if not installing[lang] then
        installing[lang] = true
        missing[#missing + 1] = lang
      end
    end
    if #missing == 0 then return end
    treesitter().install(missing):await(function(err)
      vim.schedule(function()
        for _, lang in ipairs(missing) do
          installing[lang] = nil
        end
        if err then
          vim.notify('Tree-sitter installation: ' .. tostring(err), vim.log.levels.WARN)
          return
        end
        -- Attach to buffers opened while the installation was running.
        for _, buf in ipairs(vim.api.nvim_list_bufs()) do
          if vim.api.nvim_buf_is_loaded(buf) then
            local lang = vim.treesitter.language.get_lang(vim.bo[buf].filetype)
            if lang and vim.tbl_contains(missing, lang) then treesitter_try_attach(buf, lang) end
            if vim.bo[buf].filetype == 'quarto' and (vim.tbl_contains(missing, 'markdown') or vim.tbl_contains(missing, 'yaml')) then
              local active = false
              for _, client in ipairs(vim.lsp.get_clients { bufnr = buf }) do
                if vim.startswith(client.name, 'otter-ls') then
                  active = true
                  break
                end
              end
              if not active then vim.api.nvim_buf_call(buf, function() pcall(require('quarto').activate) end) end
            end
          end
        end
      end)
    end)
  end

  -- Only discover/install parsers for a real filetype, including injections.
  -- Installed parsers attach immediately; missing ones are installed asynchronously.
  local function install_for(ft, lang, attached)
    local missing = {}
    local function add(name)
      if installing[name] then return end
      local ok, present = pcall(vim.treesitter.language.add, name)
      if ok and present then return end
      available = available or treesitter().get_available()
      if vim.tbl_contains(available, name) then missing[#missing + 1] = name end
    end
    if not attached then add(lang) end
    for _, name in ipairs(related_parsers[ft] or related_parsers[lang] or {}) do
      add(name)
    end
    if #missing > 0 then install_missing(missing) end
  end

  vim.api.nvim_create_autocmd('FileType', {
    group = vim.api.nvim_create_augroup('config-treesitter', { clear = true }),
    callback = function(args)
      if vim.bo[args.buf].buftype ~= '' then return end
      local lang = vim.treesitter.language.get_lang(args.match)
      if not lang or lang == '' then
        configure_folds(args.buf, lang)
        return
      end
      local attached = treesitter_try_attach(args.buf, lang)
      if not attached then configure_folds(args.buf, lang) end
      install_for(args.match, lang, attached)
    end,
  })
end

-- Completion, snippets and editing helpers: retain startup order.
function M.setup_editing()
  -- Reuse mini.nvim for text movement and automatic pairs.
  -- Register pairs before Blink captures the existing Enter mapping.
  require('mini.move').setup()
  require('mini.pairs').setup()

  -- Load editing helpers only when a file is opened or editing begins.
  local group = vim.api.nvim_create_augroup('config-editing-on-demand', { clear = true })
  local helpers_ready = false
  local function ensure_helpers()
    if helpers_ready then return end
    vim.cmd.packadd 'friendly-snippets'
    vim.cmd.packadd 'LuaSnip'

    -- Snippets
    local ls = require 'luasnip'
    local ft = require 'luasnip.extras.filetype_functions'

    ls.setup {
      ft_func = function()
        if vim.bo.filetype == 'quarto' then
          local ok, fts = pcall(ft.from_pos_or_filetype)
          if ok then
            for _, lang in ipairs(fts) do
              if vim.tbl_contains({ 'python', 'r', 'lua', 'yaml' }, lang) then return { lang } end
            end
          end
          return { 'quarto' }
        end
        return ft.from_filetype()
      end,
      load_ft_func = ft.extend_load_ft {
        quarto = { 'markdown', 'python', 'r', 'lua', 'yaml' },
      },
      update_events = 'TextChanged,TextChangedI',
    }

    ls.filetype_extend('quarto', { 'markdown' })

    vim.keymap.set({ 'i', 's' }, '<C-j>', function()
      if ls.expand_or_jumpable() then ls.expand_or_jump() end
    end, { silent = true, desc = 'Expand or jump snippet' })
    require('luasnip.loaders.from_vscode').lazy_load()
    require('luasnip.loaders.from_lua').lazy_load {
      paths = { vim.fn.stdpath 'config' .. '/lua/snippets' },
    }
    helpers_ready = true
  end

  -- BufReadPre runs before filetype detection and the first LSP attaches.
  -- FileType covers unnamed buffers and manual filetype changes; InsertEnter
  -- covers editing a new, unnamed buffer.
  vim.api.nvim_create_autocmd({ 'BufReadPre', 'BufNewFile', 'FileType', 'InsertEnter' }, {
    group = group,
    callback = function(event)
      if vim.bo[event.buf].buftype == '' then ensure_helpers() end
    end,
  })

  -- Keep direct LuaSnip commands available before loading the plugin.
  for _, name in ipairs { 'LuaSnipListAvailable', 'LuaSnipUnlinkCurrent' } do
    vim.api.nvim_create_user_command(name, function()
      ensure_helpers()
      vim.cmd(name)
    end, {})
  end

  local citation_filetypes = { 'quarto', 'markdown', 'rmd', 'tex', 'plaintex' }
  local bibtex_ready = false
  local function ensure_bibtex()
    if bibtex_ready then return end
    vim.cmd.packadd 'blink-cmp-bibtex'

    -- Bibliography and citation completion
    local global_files = {}
    local library = vim.fn.expand '~/Documents/references.bib'
    if vim.fn.filereadable(library) == 1 then global_files = { library } end

    require('blink-cmp-bibtex').setup {
      filetypes = { 'quarto', 'markdown', 'rmd', 'tex', 'plaintex' },
      search_paths = { 'references.bib', 'bibliography.bib', '*.bib', 'bib/*.bib' },
      root_markers = { '_quarto.yml', '.git', 'texmf.cnf' },
      global_files = global_files,
      files = function(bufnr)
        local name = vim.api.nvim_buf_get_name(bufnr or 0)
        local dir = name ~= '' and vim.fs.dirname(name) or vim.fn.getcwd()
        return vim.fn.glob(dir .. '/*.bib', false, true)
      end,
      preview_style = 'apa',
      -- Explicit triggers: upstream default matchers do not advertise @ or {.
      matchers = {
        ['*'] = {
          pandoc = { trigger_characters = { '@' } },
          latex = { trigger_characters = { '{', ',' } },
        },
      },
      local_bib = {
        enabled = true,
        auto_add = false,
        create_if_missing = false,
        patterns = { 'references.bib', 'bibliography.bib' },
      },
    }
    bibtex_ready = true
  end

  vim.api.nvim_create_autocmd('FileType', {
    group = group,
    pattern = citation_filetypes,
    callback = ensure_bibtex,
  })

  vim.api.nvim_create_user_command('BibTeXCopyToLocal', function(opts)
    ensure_bibtex()
    require('blink-cmp-bibtex').copy_to_local_bib(opts.args ~= '' and opts.args or nil)
  end, { nargs = '?', desc = 'Copy a BibTeX entry to the local bib file' })

  vim.keymap.set(
    'n',
    '<leader>sb',
    function()
      require('config.ui').builtin.find_files {
        find_command = { 'rg', '--files', '-g', '*.bib' },
        prompt_title = 'Project bibliographies',
      }
    end,
    { desc = 'Find bibliography files' }
  )

  -- Code completion
  require('blink.cmp').setup {
    keymap = {
      preset = 'default',
      ['<Tab>'] = { 'select_next', 'snippet_forward', 'fallback' },
      ['<S-Tab>'] = { 'select_prev', 'snippet_backward', 'fallback' },
      ['<CR>'] = { 'accept', 'fallback' },
      ['<C-Space>'] = { 'show', 'show_documentation', 'hide_documentation' },
    },

    appearance = {
      nerd_font_variant = 'mono',
    },

    completion = {
      list = { selection = { preselect = true, auto_insert = false } },
      documentation = {
        auto_show = true,
        auto_show_delay_ms = 200,
        window = { border = 'rounded' },
      },
    },

    sources = {
      default = function()
        local sources = { 'lsp', 'path', 'snippets' }
        if vim.bo.filetype == 'quarto' then sources[#sources + 1] = 'quarto_yaml' end
        if vim.tbl_contains(citation_filetypes, vim.bo.filetype) then
          ensure_bibtex()
          sources[#sources + 1] = 'bibtex'
        end
        return sources
      end,
      providers = {
        quarto_yaml = {
          module = 'config.writing',
          name = 'Quarto YAML',
          min_keyword_length = 0,
          score_offset = 50,
        },
        path = {
          score_offset = 120,
          min_keyword_length = 0,
          opts = {
            trailing_slash = true,
            label_trailing_slash = true,
            show_hidden_files_by_default = true,
            ignore_root_slash = false,
            get_cwd = function(ctx)
              local name = vim.api.nvim_buf_get_name(ctx.bufnr)
              if name == '' or vim.bo[ctx.bufnr].buftype ~= '' then return vim.fn.getcwd() end
              return vim.fs.dirname(name) or vim.fn.getcwd()
            end,
          },
        },
        snippets = { score_offset = 100 },
        bibtex = {
          module = 'blink-cmp-bibtex',
          name = 'BibTeX',
          min_keyword_length = 0,
          score_offset = 200,
          async = false,
          timeout_ms = 1000,
        },
      },
    },

    snippets = { preset = 'luasnip' },

    fuzzy = { implementation = 'lua' },

    signature = { enabled = true },
  }
end

return M
