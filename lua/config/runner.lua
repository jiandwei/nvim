-- Run saved source files in a native terminal without blocking the editor.
local api = vim.api
local terminal = require 'config.run_terminal'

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
    require('config.repl').file(buf, file)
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
  return function() require('config.repl')[action]() end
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
