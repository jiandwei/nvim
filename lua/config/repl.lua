-- Iron owns the REPL lifecycle and code transport; Tree-sitter only
-- selects the complete expression to send. Loaded on the first RunLine.
local M = {}
local api = vim.api
local iron
local active
local launching

local function warn(message)
  vim.notify(message, vim.log.levels.WARN, { title = 'Run statement' })
end

local function executable(name)
  return vim.fn.executable(name) == 1
end

local function context(buf, row, line, forced_lang)
  local ft = forced_lang or vim.bo[buf].filetype
  if not forced_lang and (ft == 'quarto' or ft == 'rmd' or ft == 'markdown') then
    -- Restrict execution to the actual injected language, not document prose.
    local ok, lang = pcall(function()
      local parser = vim.treesitter.get_parser(buf)
      local first = (line:find('%S') or 1) - 1
      local range = { row, first, row, #line }
      parser:parse(range)
      return parser:language_for_range(range):lang()
    end)
    if not ok or not lang or lang == 'markdown' or lang == 'markdown_inline' then
      return nil, nil, nil, 'Place the cursor in a parsed R, Python or Lua code block'
    end
    ft = lang
  end
  local name = api.nvim_buf_get_name(buf)
  local dir = name ~= '' and vim.fs.dirname(name) or vim.fn.getcwd()
  if not dir or vim.fn.isdirectory(dir) ~= 1 then dir = vim.fn.getcwd() end
  local cmd, cwd, env
  if ft == 'r' then
    cwd = vim.fs.root(dir, { 'uvr.toml', 'uvr.lock' }) or dir
    if vim.uv.fs_stat(vim.fs.joinpath(cwd, 'uvr.toml')) or vim.uv.fs_stat(vim.fs.joinpath(cwd, 'uvr.lock')) then
      cmd = { 'uvr', 'run' }
    else
      cmd = { 'R', '--quiet', '--no-save', '--no-restore' }
    end
  elseif ft == 'python' then
    local root = vim.fs.root(dir, { 'uv.lock' })
    if root and executable 'uv' then
      cmd, cwd = { 'uv', 'run', 'python', '-u', '-i' }, root
    else
      local venv = vim.fs.root(dir, { '.venv' })
      local python = venv and vim.fs.joinpath(venv, '.venv', 'bin', 'python')
      if python and executable(python) then
        cmd, cwd = { python, '-u', '-i' }, venv
      elseif root then
        return nil, nil, nil, 'uv project detected; install uv or create its .venv'
      else
        cmd, cwd = { 'python3', '-u', '-i' }, dir
      end
    end
    env = { PYTHON_BASIC_REPL = '1' }
  elseif ft == 'lua' then
    cmd, cwd = { 'lua', '-i' }, dir
  else
    return nil, nil, nil, 'RunLine supports R, Python and Lua; compiled languages use :RunCode'
  end
  if not executable(cmd[1]) then return nil, nil, nil, 'Executable not found: ' .. cmd[1] end
  return { lang = ft, cmd = cmd, cwd = cwd, env = env }
end

-- Find the complete top-level expression/statement on this row. Tree-sitter
-- distinguishes strings and comments from real parentheses, braces and pipes.
-- In particular, a closing ')' on the last line belongs to the outer call.
local function statement(buf, row, col, line, lang)
  if lang == 'lua' then return line end
  local ok, code, err = pcall(function()
    local parser = vim.treesitter.get_parser(buf)
    local first = (line:find('%S') or 1) - 1
    local range = { row, first, row, #line }
    parser:parse(range)
    local language = parser:language_for_range(range)
    if language:lang() ~= lang then return nil, 'Code language is not parsed yet' end
    local tree = language:tree_for_range(range)
    if not tree then return nil, 'No syntax tree at the current line' end
    local root = tree:root()
    local chosen
    for node in root:iter_children() do
      if node:named() and node:type() ~= 'comment' then
        local sr, sc, er, ec = node:range()
        local on_row = sr <= row and (row < er or (row == er and ec > 0))
        if on_row then
          chosen = chosen or node
          local after_start = row > sr or col >= sc
          local before_end = row < er or col < ec
          if after_start and before_end then chosen = node break end
        end
      end
    end
    if not chosen then return nil, 'No executable statement on this line' end
    if chosen:has_error() then return nil, 'Incomplete or invalid statement; finish it before running' end
    local sr, sc, er, ec = chosen:range()
    -- Do not allow a statement to cross separate injected code blocks.
    if not language:contains({ sr, sc, er, ec }) then
      return nil, 'Statement crosses a code block boundary'
    end
    return vim.treesitter.get_node_text(chosen, buf)
  end)
  if not ok then return nil, 'Tree-sitter statement detection failed; check that the parser is installed' end
  return code, err
end

-- Encode newlines as literal escapes so the terminal receives one command,
-- including expressions that span multiple physical source lines.
local function quote(code)
  return '"' .. code:gsub('\\', '\\\\'):gsub('"', '\\"'):gsub('\t', '\\t'):gsub('\r', '\\r'):gsub('\n', '\\n') .. '"'
end

local function input(lang, code)
  if lang == 'python' then
    -- A trailing newline allows a full compound statement in single mode.
    return 'exec(compile(' .. quote(code .. '\n') .. ', "<nvim>", "single"))\n'
  elseif lang == 'r' then
    return 'eval(parse(text=' .. quote(code) .. '), envir=.GlobalEnv)\n'
  end
  return code .. '\n'
end

local function setup()
  if iron then return iron end
  vim.cmd.packadd 'iron.nvim'
  local core = require 'iron.core'
  local function definition(lang)
    return {
      command = function(meta)
        local ctx = launching
        if not ctx or ctx.lang ~= lang then
          local buf = meta.current_bufnr or api.nvim_get_current_buf()
          local resolved, _, _, err = context(buf, 0, '', lang)
          ctx = resolved
          if not ctx then error(err) end
        end
        -- GNU env changes only the interpreter's working directory, not the
        -- editor's cwd. Pass arguments as a list, never interpolate shell code.
        local cmd = { 'env', '-C', ctx.cwd }
        vim.list_extend(cmd, ctx.cmd)
        return cmd
      end,
      env = lang == 'python' and { PYTHON_BASIC_REPL = '1' } or nil,
      -- Keep multi-line R/Python input atomic and preserve whitespace,
      -- quoted paths, and Python's interactive expression display.
      format = function(lines)
        local code = input(lang, table.concat(lines, '\n'))
        return { (code:gsub('\n
      end,
    }
  end
  core.setup {
    config = {
      scratch_repl = false,
      buflisted = false,
      close_window_on_exit = true,
      scope = require('iron.scope').singleton,
      repl_open_cmd = 'botright 12split',
      repl_definition = {
        r = definition('r'),
        python = definition('python'),
        lua = definition('lua'),
      },
      ignore_blank_lines = false,
      highlight_last = false,
    },
  }
  iron = core
  return iron
end

local function running(meta)
  return meta and api.nvim_buf_is_valid(meta.bufnr)
    and vim.fn.jobwait({ meta.job }, 0)[1] == -1
end

local function lookup(lang)
  return require('iron.state').get_repl(lang)
end

local function ensure(ctx)
  local core = setup()
  if active and running(active.meta) then
    if active.ctx.lang ~= ctx.lang or active.ctx.cwd ~= ctx.cwd
      or not vim.deep_equal(active.ctx.cmd, ctx.cmd) then
      warn('Another REPL is active; use :RunReplStop before switching language or project')
      return
    end
    if vim.fn.bufwinid(active.meta.bufnr) == -1 then
      local win = api.nvim_get_current_win()
      core.focus_on(ctx.lang)
      if api.nvim_win_is_valid(win) then api.nvim_set_current_win(win) end
    end
    return active
  end
  -- Refuse to reuse an unrelated Iron session started outside this runner.
  local existing = lookup(ctx.lang)
  if running(existing) then
    warn('An Iron REPL is already active; close it before starting RunLine')
    return
  elseif existing and api.nvim_buf_is_valid(existing.bufnr) then
    pcall(api.nvim_buf_delete, existing.bufnr, { force = true })
  end
  launching = ctx
  local win = api.nvim_get_current_win()
  local ok, meta = pcall(core.repl_for, ctx.lang)
  launching = nil
  if api.nvim_win_is_valid(win) then api.nvim_set_current_win(win) end
  if not ok or not running(meta) then
    warn('Cannot start Iron REPL: ' .. tostring(meta))
    return
  end
  active = { ctx = ctx, meta = meta, ready = false, pending = false }
  return active
end

local function send(current, source)
  -- Iron handles terminal writes and formatting. Do not use chansend here.
  -- During deferred startup, run in the original buffer so Iron never
  -- accidentally routes this command through a different attached REPL.
  local function transmit(buf)
    if active ~= current or not running(current.meta) then return end
    if not api.nvim_buf_is_valid(buf) then return end
    local ok, err = pcall(api.nvim_buf_call, buf, function()
      iron.send(current.ctx.lang, vim.split(source, '\n', { plain = true }))
    end)
    if not ok then warn('Iron send failed: ' .. tostring(err)) end
  end
  local buf = api.nvim_get_current_buf()
  if current.ready then transmit(buf) return end
  if current.pending then warn('Interpreter is starting; retry after the prompt appears') return end
  current.pending = true
  -- Iron may create the terminal before uv/uvr has finished initializing.
  -- Check the rendered first prompt rather than sending into a package sync.
  local deadline = vim.uv.hrtime() + 15 * 1000000000
  local function wait_prompt()
    if active ~= current or not running(current.meta) then return end
    local count = api.nvim_buf_line_count(current.meta.bufnr)
    local lines = api.nvim_buf_get_lines(current.meta.bufnr, math.max(0, count - 20), count, false)
    local prompt = current.ctx.lang == 'python' and '>>> ' or '> '
    local last = ''
    for i = #lines, 1, -1 do
      if vim.trim(lines[i]) ~= '' then last = lines[i] break end
    end
    if vim.trim(last) == vim.trim(prompt) then
      current.ready, current.pending = true, false
      transmit(buf)
    elseif vim.uv.hrtime() >= deadline then
      current.pending = false
      warn('Interpreter not ready; retry once its prompt appears')
    else
      vim.defer_fn(wait_prompt, 100)
    end
  end
  wait_prompt()
end

function M.line()
  local buf = api.nvim_get_current_buf()
  if vim.bo[buf].buftype ~= '' then warn('RunLine requires a source buffer') return end
  local pos = api.nvim_win_get_cursor(0)
  local row, col = pos[1] - 1, pos[2]
  local line = api.nvim_buf_get_lines(buf, row, row + 1, false)[1]
  if not line or vim.trim(line) == '' then return end
  local ctx, _, _, err = context(buf, row, line)
  if not ctx then warn(err) return end
  if line:match('^%s*#') and (ctx.lang == 'r' or ctx.lang == 'python') then return end
  local source, statement_err = statement(buf, row, col, line, ctx.lang)
  if not source then warn(statement_err) return end
  local current = ensure(ctx)
  if current then send(current, source) end
end

function M.show()
  if not active or not running(active.meta) then warn('No active interactive session') return end
  iron.focus_on(active.ctx.lang)
end

function M.stop()
  if not active or not running(active.meta) then warn('No running interactive session') return end
  local meta = active.meta
  active = nil
  -- Stop explicitly, including interpreters waiting for input. Iron handles
  -- the terminal/window cleanup on exit.
  vim.fn.jobstop(meta.job)
end

return M
, '\r')) }
      end,
    }
  end
  core.setup {
    config = {
      scratch_repl = false,
      buflisted = false,
      close_window_on_exit = true,
      scope = require('iron.scope').singleton,
      repl_open_cmd = 'botright 12split',
      repl_definition = {
        r = definition('r'),
        python = definition('python'),
        lua = definition('lua'),
      },
      ignore_blank_lines = false,
      highlight_last = false,
    },
  }
  iron = core
  return iron
end

local function running(meta)
  return meta and api.nvim_buf_is_valid(meta.bufnr)
    and vim.fn.jobwait({ meta.job }, 0)[1] == -1
end

local function lookup(lang)
  return require('iron.state').get_repl(lang)
end

local function ensure(ctx)
  local core = setup()
  if active and running(active.meta) then
    if active.ctx.lang ~= ctx.lang or active.ctx.cwd ~= ctx.cwd
      or not vim.deep_equal(active.ctx.cmd, ctx.cmd) then
      warn('Another REPL is active; use :RunReplStop before switching language or project')
      return
    end
    if vim.fn.bufwinid(active.meta.bufnr) == -1 then
      local win = api.nvim_get_current_win()
      core.focus_on(ctx.lang)
      if api.nvim_win_is_valid(win) then api.nvim_set_current_win(win) end
    end
    return active
  end
  -- Refuse to reuse an unrelated Iron session started outside this runner.
  local existing = lookup(ctx.lang)
  if running(existing) then
    warn('An Iron REPL is already active; close it before starting RunLine')
    return
  elseif existing and api.nvim_buf_is_valid(existing.bufnr) then
    pcall(api.nvim_buf_delete, existing.bufnr, { force = true })
  end
  launching = ctx
  local win = api.nvim_get_current_win()
  local ok, meta = pcall(core.repl_for, ctx.lang)
  launching = nil
  if api.nvim_win_is_valid(win) then api.nvim_set_current_win(win) end
  if not ok or not running(meta) then
    warn('Cannot start Iron REPL: ' .. tostring(meta))
    return
  end
  active = { ctx = ctx, meta = meta, ready = false, pending = false }
  return active
end

local function send(current, source)
  -- Iron handles terminal writes and formatting. Do not use chansend here.
  -- During deferred startup, run in the original buffer so Iron never
  -- accidentally routes this command through a different attached REPL.
  local function transmit(buf)
    if active ~= current or not running(current.meta) then return end
    if not api.nvim_buf_is_valid(buf) then return end
    local ok, err = pcall(api.nvim_buf_call, buf, function()
      iron.send(current.ctx.lang, vim.split(source, '\n', { plain = true }))
    end)
    if not ok then warn('Iron send failed: ' .. tostring(err)) end
  end
  local buf = api.nvim_get_current_buf()
  if current.ready then transmit(buf) return end
  if current.pending then warn('Interpreter is starting; retry after the prompt appears') return end
  current.pending = true
  -- Iron may create the terminal before uv/uvr has finished initializing.
  -- Check the rendered first prompt rather than sending into a package sync.
  local deadline = vim.uv.hrtime() + 15 * 1000000000
  local function wait_prompt()
    if active ~= current or not running(current.meta) then return end
    local count = api.nvim_buf_line_count(current.meta.bufnr)
    local lines = api.nvim_buf_get_lines(current.meta.bufnr, math.max(0, count - 20), count, false)
    local prompt = current.ctx.lang == 'python' and '>>> ' or '> '
    local last = ''
    for i = #lines, 1, -1 do
      if vim.trim(lines[i]) ~= '' then last = lines[i] break end
    end
    if vim.trim(last) == vim.trim(prompt) then
      current.ready, current.pending = true, false
      transmit(buf)
    elseif vim.uv.hrtime() >= deadline then
      current.pending = false
      warn('Interpreter not ready; retry once its prompt appears')
    else
      vim.defer_fn(wait_prompt, 100)
    end
  end
  wait_prompt()
end

function M.line()
  local buf = api.nvim_get_current_buf()
  if vim.bo[buf].buftype ~= '' then warn('RunLine requires a source buffer') return end
  local pos = api.nvim_win_get_cursor(0)
  local row, col = pos[1] - 1, pos[2]
  local line = api.nvim_buf_get_lines(buf, row, row + 1, false)[1]
  if not line or vim.trim(line) == '' then return end
  local ctx, _, _, err = context(buf, row, line)
  if not ctx then warn(err) return end
  if line:match('^%s*#') and (ctx.lang == 'r' or ctx.lang == 'python') then return end
  local source, statement_err = statement(buf, row, col, line, ctx.lang)
  if not source then warn(statement_err) return end
  local current = ensure(ctx)
  if current then send(current, source) end
end

function M.show()
  if not active or not running(active.meta) then warn('No active interactive session') return end
  iron.focus_on(active.ctx.lang)
end

function M.stop()
  if not active or not running(active.meta) then warn('No running interactive session') return end
  local meta = active.meta
  active = nil
  -- Stop explicitly, including interpreters waiting for input. Iron handles
  -- the terminal/window cleanup on exit.
  vim.fn.jobstop(meta.job)
end

return M
