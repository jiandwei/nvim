-- Theme and automatic light/dark switching
local function setup_theme()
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

-- Interface, indentation and text objects
require('guess-indent').setup {}

---@diagnostic disable-next-line: missing-fields
require('tokyonight').setup {
  style = 'night',
  light_style = 'day',
  styles = {
    comments = { italic = false }, -- Disable italics in comments
  },
}

setup_theme()

require('todo-comments').setup { signs = false }


if vim.g.have_nerd_font then
  require('mini.icons').setup()
  MiniIcons.mock_nvim_web_devicons()
end

local ai = require 'mini.ai'
local ts_object = ai.gen_spec.treesitter
ai.setup {
  n_lines = 500,
  custom_textobjects = {
    -- Keep the builtin f (function call) and a (argument) objects.
    F = ts_object { a = '@function.outer', i = '@function.inner' },
    c = ts_object { a = '@class.outer', i = '@class.inner' },
    o = ts_object {
      a = { '@conditional.outer', '@loop.outer' },
      i = { '@conditional.inner', '@loop.inner' },
    },
  },
}

require('mini.surround').setup()

local statusline = require 'mini.statusline'
statusline.setup { use_icons = vim.g.have_nerd_font }

---@diagnostic disable-next-line: duplicate-set-field
statusline.section_location = function() return '%2l:%-2v' end

-- Keymap discovery
local nerd = vim.g.have_nerd_font == true
require('which-key').setup {
  preset = 'modern',
  delay = 0,
  win = {
    border = 'rounded',
    padding = { 1, 2 },
    title = true,
    title_pos = 'center',
    wo = { winblend = 0 },
  },
  layout = { width = { min = 20 }, spacing = 3 },
  sort = { 'group', 'alphanum', 'case', 'mod' },
  icons = {
    mappings = nerd,
    rules = nerd and {} or false,
    group = '+',
    separator = '→',
    keys = nerd and {} or {
      Space = 'Space ', CR = 'Enter ', Esc = 'Esc ', Tab = 'Tab ',
      C = 'Ctrl-', M = 'Alt-', S = 'Shift-', D = 'Super-',
      Up = 'Up ', Down = 'Down ', Left = 'Left ', Right = 'Right ',
      BS = 'Backspace ', NL = 'Enter ',
      ScrollWheelDown = 'Scroll down ', ScrollWheelUp = 'Scroll up ',
      F1 = 'F1 ', F2 = 'F2 ', F3 = 'F3 ', F4 = 'F4 ',
      F5 = 'F5 ', F6 = 'F6 ', F7 = 'F7 ', F8 = 'F8 ',
      F9 = 'F9 ', F10 = 'F10 ', F11 = 'F11 ', F12 = 'F12 ',
    },
  },
  spec = {
    { '<leader>s', group = 'Search', mode = { 'n', 'v' } },
    { '<leader>g', group = 'Git' },
    { '<leader>h', group = 'Git hunks', mode = { 'n', 'v' } },
    { '<leader>t', group = 'Toggle' },
    { '<leader>d', group = 'Diagnostics' },
    { 'gr', group = 'LSP', mode = { 'n', 'x' } },
  },
}

vim.keymap.set('n', '<leader>?', function()
  require('which-key').show { global = false }
end, { desc = 'Show buffer keymaps' })

-- Dashboard: reuse mini.nvim rather than introducing another plugin.
-- Only initialize the starter module for an interactive empty startup or
-- when :Dashboard is requested explicitly.
local dashboard_ready = false
local function open_dashboard(buf)
  local starter = require 'mini.starter'
  if not dashboard_ready then
    local function picker(name, opts)
      return function() require('config.search').builtin[name](opts) end
    end

    local function new_quarto()
      vim.ui.input({ prompt = 'Quarto file: ', default = 'report.qmd', completion = 'file' }, function(name)
        if not name or vim.trim(name) == '' then return end
        name = vim.trim(name)
        if not name:lower():match('%.qmd$') then name = name .. '.qmd' end
        vim.cmd.edit(vim.fn.fnameescape(vim.fn.expand(name)))
      end)
    end

    -- Fit the widest line before mini.starter calculates centering. Only
    -- change displayed text; item actions retain their original paths.
    local function shorten(text, width, middle)
      if vim.fn.strdisplaywidth(text) <= width then return text end
      if width <= 1 then return '…' end
      local function take(s, limit, from_end)
        local count = vim.fn.strchars(s)
        for n = math.min(count, limit), 0, -1 do
          local part = vim.fn.strcharpart(s, from_end and (count - n) or 0, n)
          if vim.fn.strdisplaywidth(part) <= limit then return part end
        end
        return ''
      end
      if not middle then return take(text, width - 1, false) .. '…' end
      local tail = math.min(12, math.floor((width - 1) / 2))
      return take(text, width - tail - 1, false) .. '…' .. take(text, tail, true)
    end

    local function fit_content(content, buf_id)
      local win = vim.fn.bufwinid(buf_id)
      if win == -1 then return content end
      local width = math.max(1, math.min(48, vim.api.nvim_win_get_width(win) - 6))
      for _, line in ipairs(content) do
        for _, unit in ipairs(line) do
          local is_item = unit.type == 'item'
          local limit = math.max(1, width - (is_item and 2 or 0))
          local recent = is_item and unit.item.section == 'Recent files'
          unit.string = shorten(unit.string, limit, recent)
        end
      end
      return content
    end

    starter.setup {
      autoopen = false,
      evaluate_single = false,
      header = function()
        if vim.api.nvim_win_get_width(0) < 48 then return 'N E O V I M\nResearch / Code / Write' end
        return table.concat({
          [=[█   █  █████   ███   █   █  ███  █   █]=],
          [=[██  █  █      █   █  █   █   █   ██ ██]=],
          [=[█ █ █  ████   █   █  █   █   █   █ █ █]=],
          [=[█  ██  █      █   █   █ █    █   █   █]=],
          [=[█   █  █████   ███     █    ███  █   █]=],
          '',
          'Research / Code / Write',
        }, '\n')
      end,
      items = {
        { name = 'Find files', action = picker('find_files'), section = 'Workspace' },
        { name = 'Search text', action = picker('live_grep'), section = 'Workspace' },
        { name = 'Browse history', action = picker('oldfiles'), section = 'Workspace' },
        { name = 'New file', action = 'enew', section = 'Workspace' },
        { name = 'New Quarto document', action = new_quarto, section = 'Research' },
        {
          name = 'Bibliography files',
          action = picker('find_files', { find_command = { 'rg', '--files', '-g', '*.bib' }, prompt_title = 'Project bibliographies' }),
          section = 'Research',
        },
        starter.sections.recent_files(5, false, false),
        { name = 'Neovim configuration', action = picker('find_files', { cwd = vim.fn.stdpath 'config', follow = true }), section = 'Editor' },
      },
      content_hooks = {
        fit_content,
        starter.gen_hook.adding_bullet('› '),
        starter.gen_hook.aligning('center', 'center'),
      },
      footer = function()
        local v = vim.version()
        return ('Neovim %d.%d.%d\nType to filter | Up/Down + Enter\nCtrl+Q quit'):format(v.major, v.minor, v.patch)
      end,
      silent = true,
    }
    dashboard_ready = true
  end
  if vim.bo.filetype == 'ministarter' then
    starter.refresh()
  else
    starter.open(buf)
  end
end

vim.api.nvim_create_user_command('Dashboard', function() open_dashboard() end, { desc = 'Open Neovim dashboard' })

vim.api.nvim_create_autocmd('VimEnter', {
  group = vim.api.nvim_create_augroup('config-dashboard', { clear = true }),
  once = true,
  nested = true,
  callback = function()
    if #vim.api.nvim_list_uis() == 0 or vim.fn.argc() ~= 0 then return end
    if vim.v.this_session ~= '' or #vim.api.nvim_list_wins() ~= 1 then return end
    local buf = vim.api.nvim_get_current_buf()
    if vim.bo[buf].buftype ~= '' or vim.bo[buf].filetype ~= '' or vim.bo[buf].modified then return end
    if vim.api.nvim_buf_get_name(buf) ~= '' or vim.api.nvim_buf_line_count(buf) ~= 1 then return end
    if vim.api.nvim_buf_get_lines(buf, 0, 1, false)[1] ~= '' then return end
    open_dashboard(buf)
  end,
})
