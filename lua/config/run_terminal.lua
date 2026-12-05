-- One terminal buffer per language, one shared visible output window.
local M = {}
local api = vim.api
local buffers = {}
local window, last

local function valid(buf)
  return buf and api.nvim_buf_is_valid(buf)
end

function M.current()
  local buf = api.nvim_get_current_buf()
  for lang, target in pairs(buffers) do
    if target == buf then return lang end
  end
  local ft = vim.bo[buf].filetype
  if vim.tbl_contains({ 'r', 'python', 'lua', 'c', 'cpp', 'rust', 'sh', 'zsh', 'fish', 'javascript' }, ft) then return ft end
  return last
end

function M.job(lang)
  local buf = buffers[lang]
  if not valid(buf) or vim.bo[buf].buftype ~= 'terminal' then return end
  local id = vim.bo[buf].channel
  if id > 0 and vim.fn.jobwait({ id }, 0)[1] == -1 then return id end
end

function M.open(lang, target)
  local old = buffers[lang]
  if target ~= old and M.job(lang) then error('Stop the existing ' .. lang .. ' terminal first') end
  if window and api.nvim_win_is_valid(window) then
    local shown = api.nvim_win_get_buf(window)
    if not vim.tbl_contains(vim.tbl_values(buffers), shown) then
      window = nil
    elseif api.nvim_win_get_tabpage(window) ~= api.nvim_get_current_tabpage() then
      if #api.nvim_tabpage_list_wins(api.nvim_win_get_tabpage(window)) == 1 then
        error('Close the output-only tab before moving the run terminal')
      end
      api.nvim_win_hide(window)
      window = nil
    end
  else
    window = nil
  end
  if not window then
    vim.cmd 'botright 12split'
    window = api.nvim_get_current_win()
  end
  vim.bo[target].bufhidden = 'hide'
  api.nvim_win_set_buf(window, target)
  api.nvim_set_current_win(window)
  vim.wo[window].number = false
  vim.wo[window].relativenumber = false
  vim.wo[window].signcolumn = 'no'
  vim.wo[window].foldcolumn = '0'
  vim.wo[window].list = false
  buffers[lang], last = target, lang
  if valid(old) and old ~= target and #vim.fn.win_findbuf(old) == 0 then
    pcall(api.nvim_buf_delete, old, { force = true })
  end
  return window
end

function M.show(lang)
  lang = lang or M.current()
  if not lang or not valid(buffers[lang]) then
    vim.notify('No code output yet')
    return
  end
  return M.open(lang, buffers[lang])
end

function M.stop(lang)
  lang = lang or M.current()
  local job = lang and M.job(lang)
  if job then vim.fn.jobstop(job) else vim.notify('No running program') end
end

return M
