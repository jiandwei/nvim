-- Code execution: per-language terminals, Iron REPL and native compiler jobs.

-- Terminal buffer and window management
local terminal = (function()
  -- One terminal buffer per language, one shared visible output window.
  local M = {}
  local api = vim.api
  local buffers = {}
  local window, last

  local function valid(buf)
    return buf and api.nvim_buf_is_valid(buf)
  end

  function M.current()
    local buf = api.nvim_get_current_buf()
    for lang, target in pairs(buffers) do
      if target == buf then return lang end
    end
    local ft = vim.bo[buf].filetype
    if vim.tbl_contains({ 'r', 'python', 'lua', 'c', 'cpp', 'rust', 'sh', 'zsh', 'fish', 'javascript' }, ft) then return ft end
    return last
  end

  function M.job(lang)
    local buf = buffers[lang]
    if not valid(buf) or vim.bo[buf].buftype ~= 'terminal' then return end
    local id = vim.bo[buf].channel
    if id > 0 and vim.fn.jobwait({ id }, 0)[1] == -1 then return id end
  end

  function M.open(lang, target)
    local old = buffers[lang]
    if target ~= old and M.job(lang) then error('Stop the existing ' .. lang .. ' terminal first') end
    if window and api.nvim_win_is_valid(window) then
      local shown = api.nvim_win_get_buf(window)
      if not vim.tbl_contains(vim.tbl_values(buffers), shown) then
        window = nil
      elseif api.nvim_win_get_tabpage(window) ~= api.nvim_get_current_tabpage() then
        if #api.nvim_tabpage_list_wins(api.nvim_win_get_tabpage(window)) == 1 then
          error('Close the output-only tab before moving the run terminal')
        end
        api.nvim_win_hide(window)
        window = nil
      end
    else
      window = nil
    end
    if not window then
      vim.cmd 'botright 12split'
      window = api.nvim_get_current_win()
    end
    vim.bo[target].bufhidden = 'hide'
    api.nvim_win_set_buf(window, target)
    api.nvim_set_current_win(window)
    vim.wo[window].number = false
    vim.wo[window].relativenumber = false
    vim.wo[window].signcolumn = 'no'
    vim.wo[window].foldcolumn = '0'
    vim.wo[window].list = false
    buffers[lang], last = target, lang
    if valid(old) and old ~= target and #vim.fn.win_findbuf(old) == 0 then
      pcall(api.nvim_buf_delete, old, { force = true })
    end
    return window
  end

  function M.show(lang)
    lang = lang or M.current()
    if not lang or not valid(buffers[lang]) then
      vim.notify('No code output yet')
      return
    end
    return M.open(lang, buffers[lang])
  end

  function M.stop(lang)
    lang = lang or M.current()
    local job = lang and M.job(lang)
    if job then vim.fn.jobstop(job) else vim.notify('No running program') end
  end

  return M
end)()

-- Construct the interactive execution adapter only on first use.
local repl
local function create_repl()
  -- Iron manages terminal creation, reuse, transport and cleanup.
  local M = {}
  local api = vim.api
  local iron
  local sessions = {}
  local launching
  local last

  local function warn(message)
    vim.notify(message, vim.log.levels.WARN, { title = 'Run statement' })
  end

  local function executable(name)
    return vim.fn.executable(name) == 1
  end

  local function context(buf, lang)
    local name = api.nvim_buf_get_name(buf)
    local dir = name ~= '' and vim.fs.dirname(name) or vim.fn.getcwd()
    if not dir or vim.fn.isdirectory(dir) ~= 1 then dir = vim.fn.getcwd() end
    local cmd, cwd
    if lang == 'r' then
      cwd = vim.fs.root(dir, { 'uvr.toml', 'uvr.lock' })
      if cwd then
        cmd = { 'uvr', 'run' }
      else
        cmd, cwd = { 'R', '--quiet', '--no-save', '--no-restore' }, dir
      end
    elseif lang == 'python' then
      local root = vim.fs.root(dir, { 'uv.lock' })
      local venv = vim.fs.root(dir, { '.venv' })
      local python = venv and vim.fs.joinpath(venv, '.venv', 'bin', 'python')
      if root and executable 'uv' then
        cmd, cwd = { 'uv', 'run', 'python', '-u', '-i' }, root
      elseif python and executable(python) then
        cmd, cwd = { python, '-u', '-i' }, venv
      elseif root then
        return nil, 'Install uv or create the project .venv'
      else
        cmd, cwd = { 'python3', '-u', '-i' }, dir
      end
    elseif lang == 'lua' then
      cmd, cwd = { 'lua', '-i' }, dir
    else
      return nil, 'Interactive execution supports R, Python and Lua'
    end
    if not executable(cmd[1]) then return nil, 'Executable not found: ' .. cmd[1] end
    return { lang = lang, cwd = cwd, cmd = cmd }
  end

  -- Locate the next executable top-level node at or after an exclusive end
  -- position. Ignore comments and Markdown prose; do not execute the next node.
  local function next_statement(parser, language, tree, row, col, document)
    local best
    local function consider(t, lang)
      if not vim.tbl_contains({ 'r', 'python', 'lua' }, lang:lang()) then return end
      for node in t:root():iter_children() do
        if node:named() and node:type() ~= 'comment' then
          local sr, sc, er, ec = node:range()
          if (sr > row or (sr == row and sc >= col))
            and (er > sr or ec > sc)
            and lang:contains({ sr, sc, er, ec })
            and (not best or sr + 1 < best[1] or (sr + 1 == best[1] and sc < best[2])) then
            best = { sr + 1, sc }
          end
        end
      end
    end
    consider(tree, language)
    -- When leaving a fenced code block, inspect the remaining injected trees.
    -- Ordinary source files never require this extra whole-document parse.
    if not best and document then
      pcall(function()
        parser:parse(true)
        parser:for_each_tree(consider)
      end)
    end
    return best
  end

  local function next_lua_line(buf, row)
    for i, line in ipairs(api.nvim_buf_get_lines(buf, row + 1, -1, false)) do
      local first = line:find('%S')
      if first and not line:match('^%s*%-%-') then return { row + i + 1, first - 1 } end
    end
  end

  -- Select one complete top-level statement, including injected code.
  local function statement(buf)
    local pos = api.nvim_win_get_cursor(0)
    local row, col = pos[1] - 1, pos[2]
    local line = api.nvim_buf_get_lines(buf, row, row + 1, false)[1] or ''
    if vim.trim(line) == '' then return end
    local ft = vim.bo[buf].filetype
    if ft == 'lua' then
      if line:match('^%s*%-%-') then return end
      return 'lua', line, nil, next_lua_line(buf, row)
    end
    local ok, lang, source, err, next_pos = pcall(function()
      local range = { row, (line:find('%S') or 1) - 1, row, #line }
      local parser = vim.treesitter.get_parser(buf)
      parser:parse(range)
      local language = parser:language_for_range(range)
      local name = language:lang()
      if name ~= 'r' and name ~= 'python' and name ~= 'lua' then
        return nil, nil, 'Place the cursor in R, Python or Lua code'
      end
      if (name == 'lua' and line:match('^%s*%-%-')) or line:match('^%s*#') then return end
      local tree = language:tree_for_range(range)
      if not tree then return nil, nil, 'No syntax tree at the current line' end
      local document = ft == 'quarto' or ft == 'rmd' or ft == 'markdown'
      if name == 'lua' then
        -- Lua retains its existing single-line execution semantics.
        for i, text in ipairs(api.nvim_buf_get_lines(buf, row + 1, -1, false)) do
          local r = row + i
          local first = text:find('%S')
          if first and not text:match('^%s*%-%-') then
            if not language:contains({ r, first - 1, r, #text }) then break end
            return name, line, nil, { r + 1, first - 1 }
          end
        end
        return name, line, nil, next_statement(parser, language, tree, row + 1, 0, document)
      end
      local chosen
      for node in tree:root():iter_children() do
        if node:named() and node:type() ~= 'comment' then
          local sr, sc, er, ec = node:range()
          if sr <= row and (row < er or (row == er and ec > 0)) then
            chosen = chosen or node
            if (row > sr or col >= sc) and (row < er or col < ec) then
              chosen = node
              break
            end
          end
        end
      end
      if not chosen then return nil, nil, 'No executable statement on this line' end
      if chosen:has_error() then return nil, nil, 'Finish the incomplete statement before running' end
      local sr, sc, er, ec = chosen:range()
      if not language:contains({ sr, sc, er, ec }) then return nil, nil, 'Statement crosses a code block boundary' end
      local source = vim.treesitter.get_node_text(chosen, buf)
      return name, source, nil, next_statement(parser, language, tree, er, ec, document)
    end)
    if not ok then return nil, nil, 'Tree-sitter parser unavailable; check the current filetype' end
    return lang, source, err, next_pos
  end

  -- Iron's formatter API: transmit one complete R/Python expression without
  -- changing embedded newlines, indentation or escaped file paths.
  local function quote(code)
    return '"' .. code:gsub('\\', '\\\\'):gsub('"', '\\"'):gsub('\t', '\\t'):gsub('\r', '\\r'):gsub('\n', '\\n') .. '"'
  end

  local function format(lang, lines)
    local code = table.concat(lines, '\n')
    if lang == 'lua' then return { code .. '\r' } end
    if lang == 'python' then code = code .. '\n' end
    local quoted = quote(code)
    if lang == 'r' then return { 'eval(parse(text=' .. quoted .. '), envir=.GlobalEnv)\r' } end
    return { 'exec(compile(' .. quoted .. ', "<nvim>", "single"))\r' }
  end

  local function setup()
    if iron then return iron end
    vim.cmd.packadd 'iron.nvim'
    local core = require 'iron.core'
    local function definition(lang)
      return {
        command = function(meta)
          local ctx, err = context(meta.current_bufnr or api.nvim_get_current_buf(), lang)
          if not ctx then error(err) end
          return vim.list_extend({ 'env', '-C', ctx.cwd }, ctx.cmd)
        end,
        env = lang == 'python' and { PYTHON_BASIC_REPL = '1' } or nil,
        format = function(lines) return format(lang, lines) end,
      }
    end
    core.setup {
      config = {
        scope = require('iron.scope').singleton,
        repl_open_cmd = function(buf)
          local lang = launching or vim.bo.filetype
          return terminal.open(lang, buf)
        end,
        close_window_on_exit = false,
        repl_definition = {
          r = definition('r'),
          python = definition('python'),
          lua = definition('lua'),
        },
        highlight_last = false,
      },
    }
    iron = core
    return iron
  end

  local function running(meta)
    return meta and api.nvim_buf_is_valid(meta.bufnr) and vim.fn.jobwait({ meta.job }, 0)[1] == -1
  end

  local function send(buf, lang, source, shortcut)
    local ctx, err = context(buf, lang)
    if not ctx then warn(err) return false end
    local core = setup()
    local meta = require('iron.state').get_repl(lang)
    local active = sessions[lang]
    local win = api.nvim_get_current_win()
    if active and running(active.meta) then
      if not vim.deep_equal(active.ctx, ctx) or not meta or active.meta.job ~= meta.job then
        warn('Stop the ' .. lang .. ' session before switching its project')
        return false
      end
      local ok, open_err = pcall(terminal.open, lang, meta.bufnr)
      if api.nvim_win_is_valid(win) then api.nvim_set_current_win(win) end
      if not ok then warn(tostring(open_err)) return false end
      last = lang
      if not active.ready then
        local count = api.nvim_buf_line_count(meta.bufnr)
        local lines = api.nvim_buf_get_lines(meta.bufnr, math.max(0, count - 20), count, false)
        local prompt = ''
        for i = #lines, 1, -1 do
          if vim.trim(lines[i]) ~= '' then prompt = vim.trim(lines[i]) break end
        end
        if prompt ~= (lang == 'python' and '>>>' or '>') then
          warn('Wait for the interpreter prompt, then press ' .. shortcut .. ' again')
          return false
        end
        active.ready = true
      end
      local ok, send_err = pcall(core.send, lang, vim.split(source, '\n', { plain = true }))
      if not ok then warn('Iron send failed: ' .. tostring(send_err)) return false end
      return true
    end
    if running(meta) then warn('Close the existing Iron session before using the runner') return false end
    -- Clear Iron's exited session metadata; the shared window replaces its buffer.
    if meta then require('iron.state').set_repl(lang, nil) end
    launching = lang
    local ok, started = pcall(core.repl_for, lang)
    launching = nil
    if api.nvim_win_is_valid(win) then api.nvim_set_current_win(win) end
    if not ok or not running(started) then warn('Cannot start Iron: ' .. tostring(started)) return false end
    sessions[lang], last = { ctx = ctx, meta = started, ready = false }, lang
    vim.notify(lang .. ' REPL started; press ' .. shortcut .. ' again when its prompt appears')
    return false
  end

  function M.line()
    local buf = api.nvim_get_current_buf()
    if vim.bo[buf].buftype ~= '' then return end
    local win = api.nvim_get_current_win()
    local lang, source, err, next_pos = statement(buf)
    if err then warn(err) return end
    if not source then return end
    if send(buf, lang, source, 'Ctrl+Enter') and next_pos
      and api.nvim_win_is_valid(win) and api.nvim_win_get_buf(win) == buf then
      api.nvim_win_set_cursor(win, next_pos)
      api.nvim_win_call(win, function() vim.cmd.normal { 'zv', bang = true } end)
    end
  end

  -- Execute the saved file in the exact same interpreter as individual lines.
  function M.file(buf, file)
    local lang = vim.bo[buf].filetype
    local path = quote(file)
    local source
    if lang == 'r' then
      source = 'source(' .. path .. ', local=.GlobalEnv, echo=TRUE, print.eval=TRUE)'
    elseif lang == 'python' then
      source = '__file__ = ' .. path .. '; exec(compile(open(__file__, "rb").read(), __file__, "exec"), globals())'
    elseif lang == 'lua' then
      source = 'dofile(' .. path .. ')'
    else
      return
    end
    send(buf, lang, source, 'Ctrl+Shift+Enter')
  end

  local function selected()
    local lang = terminal.current()
    if lang and vim.tbl_contains({ 'r', 'python', 'lua' }, lang) then return lang end
    return last
  end

  function M.show()
    local lang = selected()
    if lang then terminal.show(lang) else warn('No REPL yet') end
  end

  function M.stop()
    local lang = selected()
    if lang then terminal.stop(lang) else warn('No active REPL') end
  end

  return M
end

local function get_repl()
  if not repl then repl = create_repl() end
  return repl
end

-- File execution, commands and modifier-aware Enter mappings
-- Run saved source files in a native terminal without blocking the editor.
local api = vim.api

local function executable(name)
  return vim.fn.executable(name) == 1
end

local function project_root(path, markers)
  local marker = vim.fs.find(markers, { path = path, upward = true })[1]
  return marker and vim.fs.dirname(marker) or nil
end

-- The shell receives the compiler and filename as positional arguments,
-- never interpolated into shell source. Build in a private temp directory.
local compile = [[
tmp=$(mktemp -d "${TMPDIR:-/tmp}/nvim-run.XXXXXXXX") || exit 1
trap 'rm -rf -- "$tmp"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
"$1" "$2" -o "$tmp/program" -lm && "$tmp/program"
]]

-- Standalone Rust files use the same temporary-output policy as C/C++.
-- Keep Rust 2021 consistent with Conform's default outside Cargo projects.
local compile_rust = [[
tmp=$(mktemp -d "${TMPDIR:-/tmp}/nvim-run.XXXXXXXX") || exit 1
trap 'rm -rf -- "$tmp"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
rustc --edition=2021 --crate-name nvim_run "$1" -o "$tmp/program" && "$tmp/program"
]]

local function command(ft, file)
  local dir = vim.fs.dirname(file)
  if ft == 'c' or ft == 'cpp' then
    local compiler = ft == 'c' and 'gcc' or 'g++'
    if not executable(compiler) then return nil, nil, 'Install ' .. compiler end
    return { 'sh', '-c', compile, 'nvim-run', compiler, file }, dir
  elseif ft == 'rust' then
    local root = project_root(dir, { 'Cargo.toml' })
    if root then
      if not executable 'cargo' then return nil, nil, 'Install cargo or add it to PATH' end
      return { 'cargo', 'run', '--manifest-path', vim.fs.joinpath(root, 'Cargo.toml') }, root
    end
    if not executable 'rustc' then return nil, nil, 'Install rustc or add it to PATH' end
    return { 'sh', '-c', compile_rust, 'nvim-run', file }, dir
  elseif ft == 'sh' then
    return { vim.bo.filetype == 'sh' and vim.b.is_bash == 1 and 'bash' or 'sh', file }, dir
  elseif ft == 'zsh' or ft == 'fish' then
    return { ft, file }, dir
  elseif ft == 'javascript' then
    return { 'node', file }, dir
  end
  return nil, nil, 'No single-file runner for ' .. ft
end

local function run()
  local source = api.nvim_get_current_win()
  local buf = api.nvim_get_current_buf()
  local file = api.nvim_buf_get_name(buf)
  if vim.bo[buf].buftype ~= '' or file == '' then
    vim.notify('Open and save a source file first', vim.log.levels.WARN)
    return
  end
  local ft = vim.bo[buf].filetype
  local interactive = ft == 'r' or ft == 'python' or ft == 'lua'
  local cmd, cwd, err
  if not interactive then
    if terminal.job(ft) then
      vim.notify('A ' .. ft .. ' program is running; use :RunStop before restarting', vim.log.levels.WARN)
      return
    end
    cmd, cwd, err = command(ft, file)
    if not cmd or not executable(cmd[1]) then
      vim.notify(err or ('Executable not found: ' .. cmd[1]), vim.log.levels.WARN)
      return
    end
  end
  local ok, write_err = pcall(vim.cmd, 'update')
  if not ok or vim.bo[buf].modified or vim.fn.filereadable(file) ~= 1 then
    vim.notify('Cannot run unsaved file: ' .. tostring(write_err or file), vim.log.levels.ERROR)
    return
  end
  if interactive then
    get_repl().file(buf, file)
    return
  end
  local target = api.nvim_create_buf(false, false)
  local opened, open_err = pcall(terminal.open, ft, target)
  if not opened then
    pcall(api.nvim_buf_delete, target, { force = true })
    vim.notify(tostring(open_err), vim.log.levels.WARN)
    return
  end
  local started, id = pcall(vim.fn.jobstart, cmd, { term = true, cwd = cwd })
  if not started or id <= 0 then
    vim.notify('Cannot start program: ' .. tostring(id), vim.log.levels.ERROR)
  end
  if api.nvim_win_is_valid(source) then api.nvim_set_current_win(source) end
end

-- Load iron.nvim and the statement-selection adapter only when needed.
local function repl(action)
  return function() get_repl()[action]() end
end

api.nvim_create_user_command('RunLine', repl('line'), { desc = 'Run current statement in a persistent REPL' })
api.nvim_create_user_command('RunRepl', repl('show'), { desc = 'Show interactive code session' })
api.nvim_create_user_command('RunReplStop', repl('stop'), { desc = 'Stop interactive code session' })

api.nvim_create_user_command('RunCode', run, { desc = 'Run current source file' })
api.nvim_create_user_command('RunOutput', function() terminal.show() end, { desc = 'Show language terminal' })
api.nvim_create_user_command('RunStop', function() terminal.stop() end, { desc = 'Stop language terminal' })

-- Modifier-aware Enter shortcuts are local to source buffers. Do not
-- override an existing binding or the normal Enter completion key.
local statement_filetypes = { r = true, python = true, lua = true, quarto = true, rmd = true, markdown = true }
local runnable_filetypes = { c = true, cpp = true, rust = true, r = true, python = true, lua = true, sh = true, zsh = true, fish = true, javascript = true }

local function bind_enter(buf, lhs, command, desc)
  api.nvim_buf_call(buf, function()
    for _, mode in ipairs { 'n', 'i' } do
      if vim.fn.maparg(lhs, mode) == '' then
        local rhs = (mode == 'i' and '<Esc>' or '') .. '<cmd>' .. command .. '<CR>'
        vim.keymap.set(mode, lhs, rhs, { buffer = buf, silent = true, desc = desc })
      end
    end
  end)
end

local filetypes = vim.tbl_deep_extend('force', statement_filetypes, runnable_filetypes)
api.nvim_create_autocmd('FileType', {
  group = api.nvim_create_augroup('config-run-enter', { clear = true }),
  pattern = vim.tbl_keys(filetypes),
  callback = function(event)
    if vim.bo[event.buf].buftype ~= '' then return end
    if statement_filetypes[event.match] then
      bind_enter(event.buf, '<C-CR>', 'RunLine', 'Run statement and advance')
    end
    if runnable_filetypes[event.match] then
      bind_enter(event.buf, '<C-S-CR>', 'RunCode', 'Run current file')
    end
  end,
})
