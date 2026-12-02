local gh = require 'config.pack'

vim.pack.add { gh 'MeanderingProgrammer/render-markdown.nvim' }

require('render-markdown').setup {
  file_types = { 'markdown', 'quarto', 'rmd' },
  render_modes = { 'n', 'c', 't' },
  debounce = 100,
  max_file_size = 2.0,
  nested = false,
  anti_conceal = { enabled = true, above = 0, below = 0 },
  heading = {
    sign = false,
    width = 'full',
    icons = { '󰲡 ', '󰲣 ', '󰲥 ', '󰲧 ', '󰲩 ', '󰲫 ' },
  },
  code = {
    sign = false,
    style = 'full',
    width = 'full',
    conceal_delimiters = false,
    language_icon = vim.g.have_nerd_font == true,
    border = 'none',
  },
  bullet = { icons = { '●', '○', '◆', '◇' } },
  pipe_table = { preset = 'round', cell = 'padded' },
  quote = { icon = '▋' },
  dash = { icon = '─' },
  -- Render LaTeX as Unicode when a converter is installed; keep source editable.
  latex = {
    enabled = vim.fn.executable 'utftex' == 1 or vim.fn.executable 'latex2text' == 1,
    converter = { 'utftex', 'latex2text' },
    inline = true,
    block = true,
    position = 'replace',
    highlight = 'RenderMarkdownMath',
    top_pad = 0,
    bottom_pad = 0,
  },
  -- Keep citation text and document paths visible.
  link = { enabled = false },
  -- Preserve YAML metadata and avoid concealing arbitrary document text.
  document = { enabled = false },
  -- Do not start another LSP for Markdown completion.
  completions = { lsp = { enabled = false } },
}

vim.api.nvim_create_autocmd('FileType', {
  group = vim.api.nvim_create_augroup('config-markdown-ui', { clear = true }),
  pattern = { 'markdown', 'quarto', 'rmd' },
  callback = function(event)
    vim.keymap.set('n', '<leader>tm', '<cmd>RenderMarkdown buf_toggle<CR>', {
      buffer = event.buf,
      desc = 'Toggle Markdown rendering',
    })
  end,
})
