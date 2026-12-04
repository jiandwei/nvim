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

    local function dashboard_colors()
      local light = vim.o.background == 'light'
      local palette = light and {
        blue = '#34548a', teal = '#166775', muted = '#617097',
        rule = '#a8aecb', fg = '#343b58', selection = '#c4d2f0',
      } or {
        blue = '#7aa2f7', teal = '#73daca', muted = '#909cba',
        rule = '#414868', fg = '#c0caf5', selection = '#292e42',
      }
      local highlights = {
        DashboardLogo = { fg = palette.blue, bold = true },
        DashboardAccent = { fg = palette.teal, bold = true },
        DashboardRule = { fg = palette.rule },
        DashboardMeta = { fg = palette.muted },
        MiniStarterHeader = { fg = palette.blue, bold = true },
        MiniStarterSection = { fg = palette.teal, bold = true },
        MiniStarterItem = { fg = palette.fg },
        MiniStarterItemBullet = { fg = palette.teal },
        MiniStarterItemPrefix = { fg = palette.blue, bold = true },
        MiniStarterCurrent = { fg = palette.fg, bg = palette.selection, bold = true },
        MiniStarterFooter = { fg = palette.muted },
        MiniStarterInactive = { link = 'Comment' },
        MiniStarterQuery = { fg = palette.teal, bold = true },
      }
      for name, spec in pairs(highlights) do vim.api.nvim_set_hl(0, name, spec) end
    end

    local function layout(content, buf_id)
      local win = vim.fn.bufwinid(buf_id)
      if win == -1 then return content end
      local width = math.max(1, math.min(48, vim.api.nvim_win_get_width(win) - 4))
      local function pad(n) return { string = string.rep(' ', math.max(0, n)), type = 'empty' } end
      for _, line in ipairs(content) do
        local unit = line[1]
        if unit and (unit.type == 'header' or unit.type == 'footer') then
          unit.string = shorten(unit.string, width, false)
          if unit.type == 'header' then
            if unit.string:find('RESEARCH', 1, true) then
              unit.hl = 'DashboardAccent'
            elseif unit.string:find('─', 1, true) then
              unit.hl = 'DashboardRule'
            else
              unit.hl = 'DashboardLogo'
            end
          else
            unit.hl = unit.string:find('─', 1, true) and 'DashboardRule' or 'DashboardMeta'
          end
          table.insert(line, 1, pad(math.floor((width - vim.fn.strdisplaywidth(unit.string)) / 2)))
        elseif unit and unit.type == 'section' then
          unit.string = shorten(unit.string:upper(), width, false)
          local rest = width - vim.fn.strdisplaywidth(unit.string) - 2
          if rest > 0 then
            line[#line + 1] = { string = '  ' .. string.rep('─', rest), type = 'empty', hl = 'DashboardRule' }
          end
        else
          for _, item in ipairs(line) do
            if item.type == 'item' then
              item.string = shorten(item.string, math.max(1, width - 2), item.item.section == 'Recent files')
            end
          end
        end
      end
      return content
    end

    local function recent_files()
      local height = vim.api.nvim_win_get_height(0)
      local count = height >= 36 and 4 or (height >= 27 and 2 or 1)
      return starter.sections.recent_files(count, false, function(path)
        return '  ·  ' .. vim.fn.fnamemodify(vim.fs.dirname(path), ':~:.')
      end)()
    end

    starter.setup {
      autoopen = false,
      evaluate_single = false,
      header = function()
        local width = vim.api.nvim_win_get_width(0)
        local height = vim.api.nvim_win_get_height(0)
        if width < 48 or height < 29 then
          return 'N E O V I M\nRESEARCH  /  CODE  /  WRITE'
        end
        return table.concat({
          '███╗   ██╗██╗   ██╗██╗███╗   ███╗',
          '████╗  ██║██║   ██║██║████╗ ████║',
          '██╔██╗ ██║██║   ██║██║██╔████╔██║',
          '██║╚██╗██║╚██╗ ██╔╝██║██║╚██╔╝██║',
          '██║ ╚████║ ╚████╔╝ ██║██║ ╚═╝ ██║',
          '╚═╝  ╚═══╝  ╚═══╝  ╚═╝╚═╝     ╚═╝',
          'N E O V I M',
          '',
          'RESEARCH  /  CODE  /  WRITE',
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
        recent_files,
        { name = 'Neovim configuration', action = picker('find_files', { cwd = vim.fn.stdpath 'config', follow = true }), section = 'Editor' },
      },
      content_hooks = {
        starter.gen_hook.indexing('all'),
        layout,
        starter.gen_hook.adding_bullet('› '),
        starter.gen_hook.aligning('center', 'center'),
      },
      footer = function()
        local v = vim.version()
        local cwd = vim.fn.fnamemodify(vim.fn.getcwd(), ':~')
        return table.concat({
          ('Neovim %d.%d.%d  ·  %s'):format(v.major, v.minor, v.patch, cwd),
          'Type to filter  ·  Enter to open  ·  Ctrl-Q quit',
        }, '\n')
      end,
      silent = true,
    }
    dashboard_colors()
    vim.api.nvim_create_autocmd('ColorScheme', {
      group = vim.api.nvim_create_augroup('config-dashboard-colors', { clear = true }),
      callback = dashboard_colors,
    })
    vim.api.nvim_create_autocmd('VimResized', {
      group = vim.api.nvim_create_augroup('config-dashboard-resize', { clear = true }),
      callback = function()
        if vim.bo.filetype == 'ministarter' then starter.refresh() end
      end,
    })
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
