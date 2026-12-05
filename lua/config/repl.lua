-- Iron manages terminal creation, reuse, transport and cleanup.
local M = {}
local api = vim.api
local iron
local active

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

-- Select one complete top-level statement, including injected code.
local function statement(buf)
  local pos = api.nvim_win_get_cursor(0)
  local row, col = pos[1] - 1, pos[2]
  local line = api.nvim_buf_get_lines(buf, row, row + 1, false)[1] or ''
  if vim.trim(line) == '' then return end
  local ft = vim.bo[buf].filetype
  if ft == 'lua' then return 'lua', line end
  local ok, lang, source, err = pcall(function()
    local range = { row, (line:find('%S') or 1) - 1, row, #line }
    local parser = vim.treesitter.get_parser(buf)
    parser:parse(range)
    local language = parser:language_for_range(range)
    local name = language:lang()
    if name == 'lua' then return name, line end
    if name ~= 'r' and name ~= 'python' then
      return nil, nil, 'Place the cursor in R, Python or Lua code'
    end
    if line:match('^%s*#') then return end
    local tree = language:tree_for_range(range)
    if not tree then return nil, nil, 'No syntax tree at the current line' end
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
    return name, vim.treesitter.get_node_text(chosen, buf)
  end)
  if not ok then return nil, nil, 'Tree-sitter parser unavailable; check the current filetype' end
  return lang, source, err
end

-- Iron's formatter API: transmit one complete R/Python expression without
-- changing embedded newlines, indentation or escaped file paths.
local function format(lang, lines)
  local code = table.concat(lines, '\n')
  if lang == 'lua' then return { code .. '\r' } end
  if lang == 'python' then code = code .. '\n' end
  local quoted = '"' .. code:gsub('\\', '\\\\'):gsub('"', '\\"'):gsub('\t', '\\t'):gsub('\r', '\\r'):gsub('\n', '\\n') .. '"'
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
      repl_open_cmd = 'botright 12split',
      close_window_on_exit = true,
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

function M.line()
  local buf = api.nvim_get_current_buf()
  if vim.bo[buf].buftype ~= '' then return end
  local lang, source, err = statement(buf)
  if err then warn(err) return end
  if not source then return end
  local ctx, context_err = context(buf, lang)
  if not ctx then warn(context_err) return end
  local core = setup()
  local meta = require('iron.state').get_repl(lang)
  if active and running(active.meta) then
    if not vim.deep_equal(active.ctx, ctx) or not meta or active.meta.job ~= meta.job then
      warn('Use :RunReplStop before switching interpreter or project')
      return
    end
    if vim.fn.bufwinid(meta.bufnr) == -1 then
      local win = api.nvim_get_current_win()
      core.focus_on(lang)
      api.nvim_set_current_win(win)
    end
    if not active.ready then
      -- No timer, delayed send or queued code during uv/uvr initialization.
      local count = api.nvim_buf_line_count(meta.bufnr)
      local lines = api.nvim_buf_get_lines(meta.bufnr, math.max(0, count - 20), count, false)
      local last = ''
      for i = #lines, 1, -1 do
        if vim.trim(lines[i]) ~= '' then last = vim.trim(lines[i]) break end
      end
      if last ~= (lang == 'python' and '>>>' or '>') then
        warn('Wait for the interpreter prompt, then press Space r l again')
        return
      end
      active.ready = true
    end
    core.send(lang, vim.split(source, '\n', { plain = true }))
    return
  end
  if running(meta) then warn('Close the existing Iron session before using RunLine') return end
  if meta and api.nvim_buf_is_valid(meta.bufnr) then api.nvim_buf_delete(meta.bufnr, { force = true }) end
  local win = api.nvim_get_current_win()
  local ok, started = pcall(core.repl_for, lang)
  if api.nvim_win_is_valid(win) then api.nvim_set_current_win(win) end
  if not ok or not running(started) then warn('Cannot start Iron: ' .. tostring(started)) return end
  active = { ctx = ctx, meta = started, ready = false }
  vim.notify('REPL started; press Space r l again when its prompt appears')
end

function M.show()
  if active and running(active.meta) then iron.focus_on(active.ctx.lang) else warn('No active REPL') end
end

function M.stop()
  if active and running(active.meta) then vim.fn.jobstop(active.meta.job) else warn('No active REPL') end
  active = nil
end

return M
