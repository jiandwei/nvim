local M = {}

function M.setup()
  -- Keep the terminal's detected background on systems without Windows interop.
  vim.cmd.colorscheme 'tokyonight'

  local wsl = vim.env.WSL_DISTRO_NAME ~= nil
    or vim.env.WSL_INTEROP ~= nil
    or vim.uv.os_uname().release:lower():find('microsoft', 1, true) ~= nil
  local windows = vim.fn.has 'win32' == 1 or wsl
  local reg = windows and vim.fn.exepath 'reg.exe' or ''
  if reg == '' then return end

  local auto = true
  local pending = false
  local closing = false
  local last_mode
  local function refresh()
    if closing or not auto or pending then return end
    pending = true
    local ok = pcall(vim.system, {
      reg, 'query',
      [[HKCU\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize]],
      '/v', 'AppsUseLightTheme',
    }, { text = true, timeout = 2000 }, function(result)
      vim.schedule(function()
        pending = false
        if closing or not auto or result.code ~= 0 then return end
        local value = (result.stdout or ''):match('AppsUseLightTheme%s+REG_DWORD%s+0[xX]([%da-fA-F]+)')
        local mode = value and tonumber(value, 16)
        if mode ~= 0 and mode ~= 1 then return end
        if last_mode == mode then return end
        last_mode = mode
        local scheme = mode == 1 and 'tokyonight-day' or 'tokyonight-night'
        if vim.g.colors_name ~= scheme then vim.cmd.colorscheme(scheme) end
      end)
    end)
    if not ok then pending = false end
  end

  local timer = vim.uv.new_timer()
  local group = vim.api.nvim_create_augroup('config-auto-theme', { clear = true })
  local function start()
    auto = true
    last_mode = nil
    refresh()
    if timer then timer:start(5000, 5000, vim.schedule_wrap(refresh)) end
  end
  local function stop()
    auto = false
    if timer then timer:stop() end
  end
  vim.api.nvim_create_autocmd('FocusGained', { group = group, callback = refresh })
  vim.api.nvim_create_autocmd('VimLeavePre', {
    group = group,
    once = true,
    callback = function()
      closing = true
      stop()
      if timer and not timer:is_closing() then timer:close() end
    end,
  })
  vim.api.nvim_create_user_command('ThemeAuto', function()
    start()
    vim.notify('Automatic Windows theme enabled')
  end, { desc = 'Follow Windows application theme' })
  vim.api.nvim_create_user_command('ThemeLight', function()
    stop()
    vim.cmd.colorscheme 'tokyonight-day'
  end, { desc = 'Use light theme manually' })
  vim.api.nvim_create_user_command('ThemeDark', function()
    stop()
    vim.cmd.colorscheme 'tokyonight-night'
  end, { desc = 'Use dark theme manually' })
  vim.keymap.set('n', '<leader>ta', function()
    if auto then
      stop()
      vim.notify('Automatic Windows theme disabled')
    else
      start()
      vim.notify('Automatic Windows theme enabled')
    end
  end, { desc = 'Toggle automatic theme' })
  vim.keymap.set('n', '<leader>tc', function()
    stop()
    vim.cmd.colorscheme(vim.o.background == 'light' and 'tokyonight-night' or 'tokyonight-day')
  end, { desc = 'Toggle light/dark theme' })
  start()
end

return M
