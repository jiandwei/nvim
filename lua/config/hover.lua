-- Automatic LSP documentation for both keyboard and mouse navigation.
-- Share one debounce timer and one owned preview; leave native K unchanged.
vim.o.mousemoveevent = true

local api = vim.api
local delay = 500
local timer = assert(vim.uv.new_timer())
local generation = 0
local source
local preview

local function close_preview()
  if preview and api.nvim_win_is_valid(preview) then
    api.nvim_win_close(preview, true)
  end
  preview = nil
end

local function invalidate()
  generation = generation + 1
  timer:stop()
  close_preview()
  source = nil
end

local function normal_mode()
  return api.nvim_get_mode().mode == 'n' and vim.fn.pumvisible() == 0
end

local function target(kind)
  if not normal_mode() then return end
  local win = api.nvim_get_current_win()
  local buf = api.nvim_win_get_buf(win)
  if vim.bo[buf].buftype ~= '' or api.nvim_win_get_config(win).relative ~= '' then return end
  local row, col
  if kind == 'mouse' then
    local pos = vim.fn.getmousepos()
    -- Do not switch windows or move the editing cursor on mouse motion.
    if pos.winid ~= win or pos.line < 1 or pos.column < 1 then return end
    row, col = pos.line - 1, pos.column - 1
  else
    local pos = api.nvim_win_get_cursor(win)
    row, col = pos[1] - 1, pos[2]
  end
  if row >= api.nvim_buf_line_count(buf) then return end
  local line = api.nvim_buf_get_lines(buf, row, row + 1, false)[1]
  if not line or col >= #line or line:sub(col + 1, col + 1):match('%s') then return end
  return { win = win, buf = buf, row = row, col = col, line = line, tick = api.nvim_buf_get_changedtick(buf) }
end

local function same_target(a, b)
  return a and b and a.win == b.win and a.buf == b.buf and a.row == b.row and a.col == b.col and a.tick == b.tick
end

local function request_hover(kind, id)
  if id ~= generation then return end
  local pos = target(kind)
  if not pos then return end
  local clients = vim.lsp.get_clients { bufnr = pos.buf, method = 'textDocument/hover' }
  local opened = false
  for _, client in ipairs(clients) do
    local params = {
      textDocument = { uri = vim.uri_from_bufnr(pos.buf) },
      position = {
        line = pos.row,
        character = vim.str_utfindex(pos.line, client.offset_encoding, pos.col, false),
      },
    }
    client:request('textDocument/hover', params, function(err, result)
      if err or not result or not result.contents or opened or id ~= generation then return end
      if not same_target(pos, target(kind)) then return end

      -- Do not replace diagnostic or manually opened LSP previews.
      local existing = vim.b[pos.buf].lsp_floating_preview
      if existing and api.nvim_win_is_valid(existing) then return end

      local lines = vim.lsp.util.convert_input_to_markdown_lines(result.contents)
      if #lines == 0 or not table.concat(lines, '\n'):find('%S') then return end
      local ok, _, win = pcall(vim.lsp.util.open_floating_preview, lines, 'markdown', {
        relative = kind == 'mouse' and 'mouse' or 'cursor',
        border = 'rounded',
        focus = false,
        focusable = false,
        max_width = math.max(1, math.min(80, vim.o.columns - 4)),
        max_height = 16,
        close_events = { 'CursorMoved', 'CursorMovedI', 'InsertEnter', 'BufLeave', 'WinLeave' },
      })
      if ok then
        opened = true
        preview = win
      end
    end, pos.buf)
  end
end

local function arm(kind)
  invalidate()
  source = kind
  local pos = target(kind)
  if not pos or #vim.lsp.get_clients { bufnr = pos.buf, method = 'textDocument/hover' } == 0 then return end
  local id = generation
  timer:start(delay, 0, vim.schedule_wrap(function()
    if id == generation and same_target(pos, target(kind)) then
      request_hover(kind, id)
    end
  end))
end

vim.keymap.set('n', '<MouseMove>', function() arm 'mouse' end, { silent = true, desc = 'Automatic mouse documentation' })

local group = api.nvim_create_augroup('config-auto-hover', { clear = true })
api.nvim_create_autocmd({ 'CursorMoved', 'BufEnter', 'InsertLeave' }, {
  group = group,
  callback = function() arm 'cursor' end,
})
-- Also support a buffer whose language server attaches after it was opened.
api.nvim_create_autocmd('CursorHold', {
  group = group,
  callback = function()
    if not source then arm 'cursor' end
  end,
})
api.nvim_create_autocmd('LspAttach', {
  group = group,
  callback = function(event)
    if event.buf == api.nvim_get_current_buf() and source ~= 'mouse' then arm 'cursor' end
  end,
})
api.nvim_create_autocmd({ 'InsertEnter', 'BufLeave', 'WinLeave', 'CmdlineEnter', 'TextChanged', 'TextChangedI' }, {
  group = group,
  callback = invalidate,
})
api.nvim_create_autocmd('ModeChanged', {
  group = group,
  pattern = 'n:*',
  callback = invalidate,
})
api.nvim_create_autocmd('VimLeavePre', {
  group = group,
  callback = function()
    invalidate()
    timer:close()
  end,
})
