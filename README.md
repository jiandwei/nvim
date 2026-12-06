# Neovim 配置

主要配置集中在 `init.lua` 与 `lua/config/` 下五个模块：

| 文件                         | 职责                                                              |
| ---------------------------- | ----------------------------------------------------------------- |
| `init.lua`                   | 初始化顺序                                                        |
| `lua/config/core.lua`        | 基础选项、原生快捷键、vim.pack、构建钩子、自动重载                |
| `lua/config/ui.lua`          | 主题、启动页、状态栏、Telescope、Git 和导航                       |
| `lua/config/development.lua` | LSP、Hover、诊断、格式化、Tree-sitter、补全、编辑辅助             |
| `lua/config/execution.lua`   | Ctrl+Enter / Ctrl+Shift+Enter、Iron、完整语句识别、每种语言的终端 |
| `lua/config/writing.lua`     | Quarto、Otter、Markdown 渲染、Quarto 专用格式化                   |

无需再在多个细碎模块之间查找同一功能。所有原有按需加载入口保留；外部语言工具仍由系统或项目环境安装。

其余文件遵循 Neovim 或工具的加载约定：

- `lua/config/health.lua`：原生 `:checkhealth config` 自检入口（原 kickstart 自检）。
- `lua/snippets/`：按文件类型加载的 LuaSnip 片段。
- `after/ftplugin/man.lua`：Man 手册缓冲区局部设置。
- `scripts/latex-build.sh`：LaTeX 外部构建脚本。
- `docs/`：专题使用说明；`.github/`、`.stylua.toml` 等为仓库维护配置。

## 使用

Neovim 0.12+；首次启动使用原生 `vim.pack` 安装插件。检查环境：`:checkhealth config`、`:checkhealth vim.lsp`。

- [代码运行](docs/run.md)
- [Rust](docs/rust.md)
- [C/C++](docs/cpp.md)
- [Man 手册](docs/man.md)
- [自动重载](docs/reload.md)
- [启动性能](docs/startup.md)
