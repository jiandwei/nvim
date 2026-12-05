# 运行代码（Linux / WSL）

每种编程语言拥有独立终端；底部只显示一个运行窗口，切换语言时显示对应终端，不关闭其他语言会话。R/Python/Lua 的逐语句与整文件执行共用 iron.nvim 解释器；C/C++/Rust/Shell/JavaScript 使用各自的原生终端。

- `Ctrl+Shift+Enter` / `:RunCode`：保存并运行当前文件。
- `Ctrl+Enter` / `:RunLine`：执行光标所在完整语句（R、Python）或当前行（Lua），保留交互环境。

两个 Enter 组合键仅在对应的源码文件类型中绑定，支持普通模式和插入模式（执行时返回普通模式），不覆盖已有映射。普通 Enter、Blink.cmp 补全及终端输入保持不变。Ctrl+Enter 也用于 Markdown/Quarto/R Markdown 中受支持的代码块；Ctrl+Shift+Enter 仅用于现有整文件运行器支持的语言，Quarto 仍使用 Space q r 渲染。终端需能区分 <C-CR> 与 <C-S-CR>，否则使用 :RunLine 或 :RunCode 命令。可在普通模式执行 `:lua print(vim.fn.keytrans(vim.fn.getcharstr()))` 后按组合键，检查实际收到的键码。
- `:RunRepl`：查看交互终端；`:RunReplStop`：结束交互解释器。
- `:RunOutput`：查看运行结果，进入结果窗口后按 `i` 可输入。
- `:RunStop`：停止当前任务。
- 终端模式按两次 Esc 返回普通模式，使用 `Ctrl-w k` 返回上方窗口。
- 运行结束后保留本语言输出；再次运行已退出的编译或脚本任务会替换该语言的旧终端缓冲区。其他语言的终端不受影响。
- 不自动终止仍在执行的同语言编译任务，先停止后才能重新运行。:RunOutput / :RunStop 优先操作当前源码语言或当前终端，否则使用最近显示的语言。

| 文件 | 执行方式 |
| --- | --- |
| C | gcc 编译并运行 |
| C++ | g++ 编译并运行 |
| Rust | Cargo 项目使用 cargo run，独立文件使用 rustc |
| R | R / uvr 持久会话内 source() |
| Python | uv / .venv / python3 持久会话内 exec() |
| Lua | Lua 持久会话内 dofile() |
| Shell | sh / bash / zsh / fish |
| JavaScript | node |

C/C++ 使用临时目录保存可执行文件，不在源码目录生成二进制；编译失败时不执行。当前仅支持单文件编译，不自动构建 CMake 或 Make 工程，不自动执行整个代码块或选区。多文件工程使用内置终端运行项目构建命令。普通脚本的工作目录为文件所在目录，uvr / uv 项目为项目根目录。uvr 和 uv 可能按其默认规则同步项目环境。

Rust 优先查找最近的 Cargo.toml，在 crate 目录执行 cargo run；独立 .rs 文件使用 Rust 2021 edition，并将可执行文件写入临时目录。多 binary、example 或虚拟 workspace 需要用户通过终端指定 cargo run --bin / --example / -p 等参数。Cargo 项目执行磁盘上的源码，不会自动保存其他缓冲区。

## 逐行执行

`Ctrl+Enter` 通过 iron.nvim 在底部分屏启动或复用一个持久交互解释器，执行当前缓冲区中光标所在完整语句，无需保存；发送成功后跳到下一条可执行语句开头，跳过空行和注释。最后一条语句不再移动。Quarto 等文档可跳过正文及围栏，定位下一个已解析的支持语言代码块。首次仅启动解释器或发送失败时不移动；异步发送成功不等于代码已经执行成功。R 使用 R/uvr run，Python 使用 uv run python、.venv 或 python3，Lua 使用 lua -i。每种语言保留一个活动 REPL。切换语言无需结束会话；切换同语言的项目时需先停止旧会话，防止混用项目环境。整文件在同一 REPL 中执行，保留已有全局变量；Python 不模拟独立脚本的 sys.argv/sys.path，Lua 的 local 变量遵循原生作用域。

R/Python 使用 Tree-sitter 识别当前顶层语句，支持跨行赋值、函数调用、管道、函数定义和完整控制语句。光标在函数体或循环内部时执行所属完整顶层语句，不单独执行局部行；不执行任意选区。语法树缺失或语句不完整时提示，不自动退回到不完整的单行执行。Lua 仍遵循原生单行 REPL 语法。请在解释器空闲、显示主提示符时发送下一行；若程序等待输入，请在终端直接输入。首次按键启动 Iron，出现标准主提示符后再按一次执行；不再使用后台轮询、延迟发送或代码队列。自定义提示符需恢复默认值。结束 REPL 后保留输出，下一次启动该语言时替换旧终端。Linux / WSL 使用 GNU env -C 设置解释器工作目录。注释、空行不发送（Lua 注释遵循原生 REPL）。

Quarto、R Markdown、Markdown 的已解析 R/Python/Lua 注入代码块可使用逐行执行，正文不执行；依赖 Tree-sitter 对应解析器与注入查询。Quarto 原有 `Space q r` 渲染功能不变。

需要对应的外部解释器或编译器在 PATH 中。例如 Ubuntu 的 GCC 工具链可用 `sudo apt install build-essential` 安装。

交互执行由 iron.nvim 管理终端、复用和代码发送，Tree-sitter 适配层负责选择语句范围。R/Python 以转义后的完整表达式发送，保留字符串、缩进和跨行代码。保留现有 arity/ty、Blink.cmp、Conform，不引入 R.nvim 的额外 R 集成。使用本配置的 :RunLine / :RunCode / :RunRepl / :RunReplStop 管理会话，避免与直接启动的 Iron REPL 混用。
