-- Reload configuration by restarting the editor, never by re-running init.lua
-- in a live instance (which would duplicate plugins, LSP clients and timers).
local api, uv = vim.api, vim.uv
local root = vim.fn.stdpath 'config'
local interval = 3000
local timer
local baseline, candidate
local notice
local restarting = false
local directories = { 'lua', 'after', 'ftplugin', 'plugin', 'lsp', 'queries' }

local function snapshot()
  local files = {}
  local function record(path)
    local stat = uv.fs_stat(path)
    if stat and stat.type == 'file' then
      files[path] = table.concat({ stat.ino, stat.size, stat.mtime.sec, stat.mtime.nsec, stat.ctime.sec, stat.ctime.nsec }, ':')
    end
  end
  local function scan(dir)
    local handle = uv.fs_scandir(dir)
    if not handle then return end
    while true do
      local name, kind = uv.fs_scandir_next(handle)
      if not name then break end
      local path = vim.fs.joinpath(dir, name)
      if kind == 'directory' then
        scan(path)
      elseif (kind == 'file' or kind == 'link') and name:match('%.%w+$') then
        local ext = name:match('%.(%w+)$')
        if ext == 'lua' or ext == 'vim' or ext == 'scm' then record(path) end
      end
    end
  end
  record(vim.fs.joinpath(root, 'init.lua'))
  record(vim.fs.joinpath(root, 'init.vim'))
  for _, dir in ipairs(directories) do scan(vim.fs.joinpath(root, dir)) end
  return files
end

local function notify_once(message, level)
  if notice == message then return end
  notice = message
  vim.notify(message, level or vim.log.levels.INFO, { title = 'Config reload' })
end

local function blocked()
  if vim.fn.exists(':restart') ~= 2 or vim.fn.has('nvim-0.12.5') ~= 1 then
    return 'Configuration changed; restart Neovim manually (automatic session restart requires 0.12.5+)'
  end
  if #api.nvim_list_uis() ~= 1 then return 'Configuration changed; restart manually in a multi-UI or headless session' end
  for _, buf in ipairs(api.nvim_list_bufs()) do
    if vim.bo[buf].modified then return 'Configuration changed; save unsaved buffers before automatic reload' end
    -- Even completed terminals may contain results the user wants to retain.
    if vim.bo[buf].buftype == 'terminal' then return 'Configuration changed; close and wipe terminal buffers before automatic reload' end
  end
end

local function check()
  if restarting or vim.v.dying ~= 0 then return end
  local current = snapshot()
  if vim.deep_equal(current, baseline) then
    candidate, notice = nil, nil
    return
  end
  -- Require two matching snapshots so a multi-file git pull is not interrupted.
  if not vim.deep_equal(current, candidate) then
    candidate, notice = current, nil
    return
  end
  if api.nvim_get_mode().mode ~= 'n' or vim.fn.pumvisible() == 1 or vim.fn.getcmdwintype() ~= '' or vim.fn.reg_executing() ~= '' then return end
  local reason = blocked()
  if reason then
    notify_once(reason, vim.log.levels.WARN)
    return
  end
  if api.nvim_win_get_config(0).relative ~= '' then return end

  -- Parse changed Lua files without executing them in the current process.
  for path, signature in pairs(current) do
    if baseline[path] ~= signature and path:sub(-4) == '.lua' then
      local chunk, err = loadfile(path)
      if not chunk then
        notify_once('Configuration has a Lua syntax error; reload postponed: ' .. tostring(err), vim.log.levels.ERROR)
        return
      end
    end
  end

  restarting = true
  -- Do not restore stale options/mappings or replay a terminal command.
  local sessionoptions = vim.o.sessionoptions
  vim.opt.sessionoptions:remove { 'options', 'localoptions', 'terminal' }
  local ok, err = pcall(vim.cmd, 'restart')
  if not ok then
    vim.o.sessionoptions = sessionoptions
    restarting = false
    -- Avoid retrying a failed restart on every timer tick.
    baseline, candidate = current, nil
    notify_once('Automatic restart failed; restart manually: ' .. tostring(err), vim.log.levels.ERROR)
  end
end

local group = api.nvim_create_augroup('config-auto-reload', { clear = true })
api.nvim_create_autocmd('VimEnter', {
  group = group,
  once = true,
  callback = function()
    baseline = snapshot()
    if #api.nvim_list_uis() == 0 then return end
    timer = assert(uv.new_timer())
    timer:start(interval, interval, vim.schedule_wrap(check))
  end,
})
api.nvim_create_autocmd('VimLeavePre', {
  group = group,
  callback = function()
    if timer and not timer:is_closing() then
      timer:stop()
      timer:close()
    end
  end,
})
