# AI 辅助编程（Linux / WSL）

原有 Blink.cmp、LSP、格式化与代码运行功能不变。AI 功能独立加载。

## GitHub Copilot：行内补全（可选）

需要 Node.js 18+ 和 GitHub Copilot 账户权限。Neovim 中执行：

    :AIEnable
    :Copilot setup

首次启用通过 vim.pack 安装官方 github/copilot.vim。登录后在支持的编程语言中自动显示行内建议。Ctrl-L 接受建议；Tab 仍由 Blink.cmp 管理。:Copilot status 检查状态；:Copilot disable 禁用本次会话。

默认不开启。希望每次启动自动开启时，将 NVIM_COPILOT=1 设为环境变量，例如在 Bash/Zsh 中：

    export NVIM_COPILOT=1

Copilot 仅默认允许 C/C++、R、Python、Lua、Shell、JS/TS、Rust、Go；Markdown、Quarto、LaTeX 等不启用。云端服务可能接收代码和上下文，敏感项目应禁用，不在配置中保存凭据。

## OpenAI Codex CLI：独立编程助手

按官方说明安装 Codex CLI，例如：

    npm install -g @openai/codex
    codex login

在 Neovim 中使用 Space a c 或 :AICodex 打开项目目录中的右侧原生终端。直接输入需求，由 CLI 自身处理授权与审批，不自动发送当前缓冲区，不覆盖安全配置。需要单独登录，使用资格及额度取决于账户。

按两次 Esc 返回普通模式，Ctrl-h 返回左侧代码窗口。Codex 写入磁盘后可执行 :checktime 检查文件变化；未保存的编辑需自行协调，建议先保存再让助手修改。终端会话关闭前，自动重载模块可能暂缓重启。

AI 建议需要审查，尤其是统计方法、科研数据处理及项目依赖修改。
