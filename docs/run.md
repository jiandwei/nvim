# 运行代码（Linux / WSL）

使用 Neovim 内置终端，异步运行当前文件，无需额外插件。

- `Space r r` / `:RunCode`：保存并运行当前文件。
- `Space r o` / `:RunOutput`：查看运行结果，进入结果窗口后按 `i` 可输入。
- `Space r s` / `:RunStop`：停止当前任务。
- 终端模式按两次 Esc 返回普通模式，使用 `Ctrl-w k` 返回上方窗口。
- 运行结束后保留输出和退出状态；再次运行会替换当前标签页中的旧输出窗口。
- 不自动终止仍在执行的程序，先停止后才能重新运行。

| 文件 | 执行方式 |
| --- | --- |
| C | gcc 编译并运行 |
| C++ | g++ 编译并运行 |
| Rust | Cargo 项目使用 cargo run，独立文件使用 rustc |
| R | uvr 项目使用 uvr run，其他使用 Rscript |
| Python | uv.lock 项目优先 uv run，其他优先 .venv 或 python3 |
| Lua | lua |
| Shell | sh / bash / zsh / fish |
| JavaScript | node |

C/C++ 使用临时目录保存可执行文件，不在源码目录生成二进制；编译失败时不执行。当前仅支持单文件编译，不自动构建 CMake 或 Make 工程，也不自动执行代码块或选区。多文件工程使用内置终端运行项目构建命令。普通脚本的工作目录为文件所在目录，uvr / uv 项目为项目根目录。uvr 和 uv 可能按其默认规则同步项目环境。

Rust 优先查找最近的 Cargo.toml，在 crate 目录执行 cargo run；独立 .rs 文件使用 Rust 2021 edition，并将可执行文件写入临时目录。多 binary、example 或虚拟 workspace 需要用户通过终端指定 cargo run --bin / --example / -p 等参数。Cargo 项目执行磁盘上的源码，不会自动保存其他缓冲区。

Quarto 文档继续使用原有的 `Space q r` 渲染功能，不经此运行器。

需要对应的外部解释器或编译器在 PATH 中。例如 Ubuntu 的 GCC 工具链可用 `sudo apt install build-essential` 安装。
