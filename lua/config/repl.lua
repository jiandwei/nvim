-- Persistent, on-demand interactive interpreter, separate from the file runner.
local M = {}
local api = vim.api
local session

local function warn(message)
  vim.notify(message, vim.log.levels.WARN, { title = 'Run line' })
end

local function alive()
  return session and api.nvim_buf_is_valid(session.buf)
    and vim.fn.jobwait({ session.job }, 0)[1] == -1
end

local function executable(name)
  return vim.fn.executable(name) == 1
end

local function context(buf, row, line)
  local ft = vim.bo[buf].filetype
  if ft == 'quarto' or ft == 'rmd' or ft == 'markdown' then
    -- Restrict execution to the actual injected language, not document prose.
    local ok, lang = pcall(function()
      local parser = vim.treesitter.get_parser(buf)
      parser:parse()
      local first = (line:find('%S') or 1) - 1
      return parser:language_for_range({ row, first, row, #line }):lang()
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

local function show_buffer(buf, focus)
  local source = api.nvim_get_current_win()
  local win
  for _, candidate in ipairs(api.nvim_tabpage_list_wins(0)) do
    if api.nvim_win_get_buf(candidate) == buf then win = candidate break end
  end
  if not win then
    vim.cmd 'botright 12split'
    win = api.nvim_get_current_win()
    api.nvim_win_set_buf(win, buf)
  else
    api.nvim_set_current_win(win)
  end
  vim.wo[win].number = false
  vim.wo[win].relativenumber = false
  vim.wo[win].signcolumn = 'no'
  vim.wo[win].foldcolumn = '0'
  vim.wo[win].list = false
  if not focus and api.nvim_win_is_valid(source) then api.nvim_set_current_win(source) end
  return win
end

local function ensure(ctx)
  if alive() then
    if session.lang ~= ctx.lang or session.cwd ~= ctx.cwd or not vim.deep_equal(session.cmd, ctx.cmd) then
      warn('Another REPL is active; use :RunReplStop before switching language or project')
      return
    end
    show_buffer(session.buf, false)
    return session
  end
  local old = session
  local source = api.nvim_get_current_win()
  local buf = api.nvim_create_buf(false, false)
  vim.bo[buf].bufhidden = 'hide'
  local win
  if old and api.nvim_buf_is_valid(old.buf) then
    for _, candidate in ipairs(api.nvim_tabpage_list_wins(0)) do
      if api.nvim_win_get_buf(candidate) == old.buf then win = candidate break end
    end
  end
  if win then
    api.nvim_set_current_win(win)
    api.nvim_win_set_buf(win, buf)
    show_buffer(buf, true)
  else
    show_buffer(buf, true)
  end

  local new = { buf = buf, lang = ctx.lang, cwd = ctx.cwd, cmd = ctx.cmd, ready = false, tail = '' }
  local ok, id = pcall(vim.fn.jobstart, ctx.cmd, {
    term = true,
    cwd = ctx.cwd,
    env = ctx.env,
    on_stdout = function(_, data)
      if session ~= new or not data or #data == 0 then return end
      -- Wait for the interpreter's first prompt (including uv/uvr startup).
      -- Only inspect output; never interpret arbitrary output as Lua.
      if new.ready then return end
      local tail = new.tail .. table.concat(data, '\n')
      tail = tail:gsub('\27%[[0-?]*[ -/]*[@-~]', ''):gsub('\r', '')
      new.tail = tail:sub(-512)
      local prompt = ctx.lang == 'python' and '>>> ' or '> '
      if new.tail:sub(-#prompt) == prompt then
        new.ready = true
        local pending = new.pending
        new.pending = nil
        if pending then
          vim.schedule(function()
            if session == new and alive() then
              local sent = pcall(api.nvim_chan_send, new.job, pending)
              if not sent then warn('Could not send the first line; retry at the REPL prompt') end
            end
          end)
        end
      end
    end,
    on_exit = function()
      new.pending = nil
    end,
  })
  if api.nvim_win_is_valid(source) then api.nvim_set_current_win(source) end
  if not ok or id <= 0 then
    pcall(api.nvim_buf_delete, buf, { force = true })
    warn('Cannot start interpreter: ' .. tostring(id))
    return
  end
  new.job = id
  session = new
  if old and api.nvim_buf_is_valid(old.buf) and #vim.fn.win_findbuf(old.buf) == 0 then
    pcall(api.nvim_buf_delete, old.buf, { force = true })
  end
  return new
end

-- Quote a single UTF-8 source line as a literal in R/Python. The original
-- buffer is never written to a temporary source file or interpolated in a shell.
local function quote(line)
  return '"' .. line:gsub('\\', '\\\\'):gsub('"', '\\"'):gsub('\t', '\\t'):gsub('\r', '\\r') .. '"'
end

local function input(lang, line)
  if lang == 'python' then
    -- "single" retains interactive expression display and rejects incomplete
    -- blocks without leaving the interpreter in continuation mode.
    return 'exec(compile(' .. quote(vim.trim(line)) .. ', "<nvim>", "single"))\n'
  elseif lang == 'r' then
    return 'eval(parse(text=' .. quote(line) .. '), envir=.GlobalEnv)\n'
  end
  return line .. '\n'
end

function M.line()
  local buf = api.nvim_get_current_buf()
  if vim.bo[buf].buftype ~= '' then warn('RunLine requires a source buffer') return end
  local row = api.nvim_win_get_cursor(0)[1] - 1
  local line = api.nvim_buf_get_lines(buf, row, row + 1, false)[1]
  if not line or vim.trim(line) == '' then return end
  local ctx, _, _, err = context(buf, row, line)
  if not ctx then warn(err) return end
  if line:match('^%s*#') and (ctx.lang == 'r' or ctx.lang == 'python') then return end
  local current = ensure(ctx)
  if not current then return end
  local code = input(ctx.lang, line)
  if not current.ready then
    if current.pending then
      warn('Interpreter is starting; wait for the first prompt')
      return
    end
    current.pending = code
    -- Don't send an old queued line unexpectedly after a slow setup.
    vim.defer_fn(function()
      if session == current and current.pending == code then
        current.pending = nil
        warn('Interpreter not ready; retry once its prompt appears')
      end
    end, 15000)
    return
  end
  local ok = pcall(api.nvim_chan_send, current.job, code)
  if not ok then warn('Could not send code; check :RunRepl') end
end

function M.show()
  if not session or not api.nvim_buf_is_valid(session.buf) then warn('No interactive session yet') return end
  show_buffer(session.buf, true)
end

function M.stop()
  if not alive() then warn('No running interactive session') return end
  session.pending = nil
  vim.fn.jobstop(session.job)
end

return M
