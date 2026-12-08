# Neovim 配置

基础配置统一放在 `init.lua`，其余功能集中在 `lua/config/` 下四个模块：

| 文件                         | 职责                                                              |
| ---------------------------- | ----------------------------------------------------------------- |
| `init.lua`                   | 基础选项、通用快捷键、vim.pack、构建钩子、自动重载、初始化顺序    |
| `lua/config/ui.lua`          | 主题、启动页、状态栏、Telescope、Git 和导航                       |
| `lua/config/development.lua` | LSP、Hover、格式化、Tree-sitter、补全、编辑辅助                   |
| `lua/config/execution.lua`   | Ctrl+Enter / Ctrl+Shift+Enter、Iron、完整语句识别、每种语言的终端 |
| `lua/config/writing.lua`     | Quarto、Otter、文档预览、Quarto 专用格式化                        |

无需再在多个细碎模块之间查找同一功能。所有原有按需加载入口保留；外部语言工具仍由系统或项目环境安装。

其余文件遵循 Neovim 或工具的加载约定：

- `lua/config/health.lua`：原生 `:checkhealth config` 自检入口（原 kickstart 自检）。
- `lua/snippets/`：按文件类型加载的 LuaSnip 片段。
- `after/ftplugin/man.lua`：Man 手册缓冲区局部设置。
- `scripts/latex-build.sh`：LaTeX 外部构建脚本。
- `.github/`、`.stylua.toml` 等为仓库维护配置。

## 使用

Neovim 0.12+；首次启动使用原生 `vim.pack` 安装插件。检查环境：`:checkhealth config`、`:checkhealth vim.lsp`。

## 文本编辑

复用已安装的 `mini.nvim`，不增加插件：

| 快捷键                                               | 功能                                           |
| ---------------------------------------------------- | ---------------------------------------------- |
| `Alt+h/j/k/l`                                        | 普通模式移动当前行或调整缩进；可视模式移动选区 |
| 以上使用 mini.move 默认映射。终端需正确传递 Alt 键。 |

自动括号与引号配对由 `mini.pairs` 提供；通用 `vim.ui.select`（例如 LSP 代码操作）由按需初始化的 `mini.pick` 提供。Telescope 文件/内容搜索、Git、LSP、LuaSnip、Blink、Conform 和 Iron 保持原有配置。Mini 的配对规则和选择界面与原插件不完全相同；普通 Enter 仍由 Blink 优先用于补全，未接受补全时回退到编辑映射。

## Quarto YAML 补全

安装 `yaml-language-server` 并确保在 PATH 中。现有 Otter、yamlls 和 Blink.cmp 共用本地 JSON Schema：`schemas/quarto.json` 用于 .qmd 的 YAML 影子文件及 _metadata.yml，`schemas/quarto-project.json` 用于 _quarto.yml 与项目 profile。Schema 覆盖常见文档、PDF/HTML、引用、计算和项目选项，允许自定义扩展字段；不是 Quarto 官方完整规范。原有全局诊断关闭状态保持不变。普通 YAML 仍可使用 SchemaStore。打开 .qmd 后使用 `:checkhealth vim.lsp` 检查 yamlls 与 otter-ls；在 YAML 区域按 Ctrl+Space 请求补全。

QMD 文档头部还提供 Blink 的 `Quarto YAML` 本地补全源：直接读取相同 Schema，在 Otter/yamlls 尚未就绪时也能补全常见的块式 YAML 键、嵌套选项、布尔值和枚举。它只在首行 `---` 开始的 front matter 内工作，不替代完整 YAML LSP，不支持任意复杂 YAML（如行内映射、数组项或多行标量）。首次安装 Markdown/YAML parser 完成后会尝试激活尚未连接 Otter 的 QMD 缓冲区。诊断保持关闭。
