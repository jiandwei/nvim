-- Run saved source files in a native terminal without blocking the editor.
local api = vim.api
local output_buf
local job

local function running()
  return job and vim.fn.jobwait({ job }, 0)[1] == -1
end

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
  elseif ft == 'r' then
    local root = project_root(dir, { 'uvr.toml', 'uvr.lock' })
    if root then
      if not executable 'uvr' then return nil, nil, 'uvr project detected; install uvr or add it to PATH' end
      return { 'uvr', 'run', file }, root
    end
    return { 'Rscript', file }, dir
  elseif ft == 'python' then
    local root = project_root(dir, { 'uv.lock' })
    if root and executable 'uv' then return { 'uv', 'run', 'python', '-u', file }, root end
    local venv = project_root(dir, { '.venv' })
    local python = venv and (venv .. '/.venv/bin/python')
    if python and executable(python) then return { python, '-u', file }, venv end
    return { 'python3', '-u', file }, dir
  elseif ft == 'lua' then
    return { 'lua', file }, dir
  elseif ft == 'sh' then
    return { vim.bo.filetype == 'sh' and vim.b.is_bash == 1 and 'bash' or 'sh', file }, dir
  elseif ft == 'zsh' or ft == 'fish' then
    return { ft, file }, dir
  elseif ft == 'javascript' then
    return { 'node', file }, dir
  end
  return nil, nil, 'No single-file runner for ' .. ft
end

local function show_output()
  if not output_buf or not api.nvim_buf_is_valid(output_buf) then
    vim.notify('No code output yet', vim.log.levels.INFO)
    return
  end
  for _, win in ipairs(api.nvim_tabpage_list_wins(0)) do
    if api.nvim_win_get_buf(win) == output_buf then
      api.nvim_set_current_win(win)
      return
    end
  end
  vim.cmd 'botright 12split'
  api.nvim_win_set_buf(0, output_buf)
end

local function run()
  if running() then
    vim.notify('A program is running; use :RunStop before starting another', vim.log.levels.WARN)
    return
  end
  local source = api.nvim_get_current_win()
  local buf = api.nvim_get_current_buf()
  local file = api.nvim_buf_get_name(buf)
  if vim.bo[buf].buftype ~= '' or file == '' then
    vim.notify('Open and save a source file first', vim.log.levels.WARN)
    return
  end
  local cmd, cwd, err = command(vim.bo[buf].filetype, file)
  if not cmd or not executable(cmd[1]) then
    vim.notify(err or ('Executable not found: ' .. cmd[1]), vim.log.levels.WARN)
    return
  end
  local ok, write_err = pcall(vim.cmd, 'update')
  if not ok or vim.bo[buf].modified or vim.fn.filereadable(file) ~= 1 then
    vim.notify('Cannot run unsaved file: ' .. tostring(write_err or file), vim.log.levels.ERROR)
    return
  end

  local old = output_buf
  local win
  if old and api.nvim_buf_is_valid(old) then
    for _, candidate in ipairs(api.nvim_tabpage_list_wins(0)) do
      if api.nvim_win_get_buf(candidate) == old then win = candidate break end
    end
  end
  if win then
    api.nvim_set_current_win(win)
  else
    vim.cmd 'botright 12split'
  end
  output_buf = api.nvim_create_buf(false, false)
  api.nvim_win_set_buf(0, output_buf)
  vim.bo[output_buf].bufhidden = 'hide'
  vim.wo.number = false
  vim.wo.relativenumber = false
  vim.wo.signcolumn = 'no'
  vim.wo.foldcolumn = '0'
  vim.wo.list = false
  if old and api.nvim_buf_is_valid(old) and #vim.fn.win_findbuf(old) == 0 then
    pcall(api.nvim_buf_delete, old, { force = true })
  end
  local started, id = pcall(vim.fn.jobstart, cmd, { term = true, cwd = cwd })
  if started and id > 0 then
    job = id
  else
    job = nil
    vim.notify('Cannot start program: ' .. tostring(id), vim.log.levels.ERROR)
  end
  if api.nvim_win_is_valid(source) then api.nvim_set_current_win(source) end
end

local function stop()
  if running() then
    vim.fn.jobstop(job)
  else
    vim.notify('No running program', vim.log.levels.INFO)
  end
end

-- Load iron.nvim and the statement-selection adapter only when needed.
local function repl(action)
  return function() require('config.repl')[action]() end
end

api.nvim_create_user_command('RunLine', repl('line'), { desc = 'Run current statement in a persistent REPL' })
api.nvim_create_user_command('RunRepl', repl('show'), { desc = 'Show interactive code session' })
api.nvim_create_user_command('RunReplStop', repl('stop'), { desc = 'Stop interactive code session' })
vim.keymap.set('n', '<leader>rl', repl('line'), { desc = 'Run current statement' })

api.nvim_create_user_command('RunCode', run, { desc = 'Run current source file' })
api.nvim_create_user_command('RunOutput', show_output, { desc = 'Show code output' })
api.nvim_create_user_command('RunStop', stop, { desc = 'Stop running program' })
require('which-key').add { { '<leader>r', group = 'Run' } }
vim.keymap.set('n', '<leader>rr', run, { desc = 'Run current file' })
vim.keymap.set('n', '<leader>ro', show_output, { desc = 'Show code output' })
vim.keymap.set('n', '<leader>rs', stop, { desc = 'Stop running program' })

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
