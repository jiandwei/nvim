-- Optional cloud coding assistance. Keep ordinary LSP/Blink independent.
local api = vim.api
local copilot_ready = false

local function enable_copilot()
  if copilot_ready then
    vim.cmd 'Copilot enable'
    return
  end
  if vim.fn.executable 'node' ~= 1 then
    vim.notify('Copilot needs Node.js 18+ on PATH', vim.log.levels.WARN)
    return
  end

  vim.g.copilot_no_tab_map = true
  -- Do not send prose, research documents, configuration data or unknown
  -- filetypes by default. This is not a substitute for checking secrets.
  vim.g.copilot_filetypes = {
    ['*'] = false,
    c = true,
    cpp = true,
    python = true,
    r = true,
    lua = true,
    sh = true,
    javascript = true,
    typescript = true,
    javascriptreact = true,
    typescriptreact = true,
    rust = true,
    go = true,
  }
  local ok, err = pcall(vim.pack.add, {
    { src = 'https://github.com/github/copilot.vim', version = 'release' },
  }, {
    load = function(plug)
      vim.cmd.packadd { args = { plug.spec.name }, bang = vim.v.vim_did_init == 0 }
    end,
  })
  if not ok then
    vim.notify('Cannot load Copilot: ' .. tostring(err), vim.log.levels.ERROR)
    return
  end
  copilot_ready = true
  -- Tab remains Blink's completion/snippet key. Ctrl-L accepts Copilot
  -- only when the user explicitly asks; it does not insert a fallback.
  vim.keymap.set('i', '<C-l>', 'copilot#Accept("")', {
    expr = true,
    replace_keycodes = false,
    silent = true,
    desc = 'Accept Copilot suggestion',
  })
  if vim.v.vim_did_init == 1 then vim.cmd 'Copilot enable' end
end

api.nvim_create_user_command('AIEnable', enable_copilot, { desc = 'Enable optional GitHub Copilot' })
if vim.env.NVIM_COPILOT == '1' then enable_copilot() end

-- Use the official Codex CLI in a native terminal. No credentials in config,
-- no automatic prompts, and no bypass of the CLI's approval/sandbox rules.
local function codex()
  if vim.fn.executable 'codex' ~= 1 then
    vim.notify('Install Codex CLI and add codex to PATH', vim.log.levels.WARN)
    return
  end
  local buf = api.nvim_get_current_buf()
  local name = api.nvim_buf_get_name(buf)
  local cwd = vim.fn.getcwd()
  if vim.bo[buf].buftype == '' and name ~= '' then
    local dir = vim.fs.dirname(name)
    if dir and vim.fn.isdirectory(dir) == 1 then cwd = dir end
  end
  local root = vim.fs.root(cwd, { '.git', 'uvr.toml', 'pyproject.toml', 'Cargo.toml', 'CMakeLists.txt', 'DESCRIPTION' }) or cwd
  vim.cmd 'botright vsplit'
  local win = api.nvim_get_current_win()
  local term = api.nvim_create_buf(false, false)
  api.nvim_win_set_buf(win, term)
  vim.bo[term].bufhidden = 'hide'
  local ok, id = pcall(vim.fn.jobstart, { 'codex' }, { cwd = root, term = true })
  if not ok or id <= 0 then
    pcall(api.nvim_win_close, win, true)
    pcall(api.nvim_buf_delete, term, { force = true })
    vim.notify('Cannot start Codex: ' .. tostring(id), vim.log.levels.ERROR)
    return
  end
  vim.wo[win].number = false
  vim.wo[win].relativenumber = false
  vim.wo[win].signcolumn = 'no'
  vim.wo[win].foldcolumn = '0'
  vim.wo[win].list = false
  vim.cmd.startinsert()
end

api.nvim_create_user_command('AICodex', codex, { desc = 'Open Codex in project terminal' })
require('which-key').add { { '<leader>a', group = 'AI' } }
vim.keymap.set('n', '<leader>ac', codex, { desc = 'Open Codex' })
