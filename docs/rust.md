# Rust 开发（Linux / WSL）

## 工具链

在 shell 配置中设置（如已设置则无需重复）：

```sh
export CARGO_HOME="${XDG_DATA_HOME:-$HOME/.local/share}/cargo"
export RUSTUP_HOME="${XDG_DATA_HOME:-$HOME/.local/share}/rustup"
export PATH="$CARGO_HOME/bin:$PATH"
```

Neovim 继承这些变量，不覆盖用户已有的 Rust 安装路径。使用 rustup 安装工具链后执行：

```sh
rustup component add rust-analyzer rustfmt clippy rust-src
rust-analyzer --version
cargo --version
```

## 编辑

打开 .rs 文件自动按需启用 rust-analyzer，沿用 nvim-lspconfig 的 Cargo workspace 定位、初始化选项与 Cargo reload 命令。Tree-sitter 解析器按需安装，Blink.cmp 提供补全，Conform 使用 rustfmt 自动格式化。Cargo.toml 继续使用 Taplo。

检查 LSP：`:checkhealth vim.lsp`。使用 `Space f` 手动格式化、`grn` 重命名、`gra` 代码操作、`Space t h` 切换 inlay hints。

## 运行

`Ctrl+Shift+Enter` 保存当前文件并运行，Cargo 项目使用 cargo run，独立 .rs 使用 rustc --edition=2021 并生成临时可执行文件。Cargo 多目标项目使用终端明确选择目标。独立文件可编译运行，但 rust-analyzer 完整语义分析通常需要 Cargo.toml 或 rust-project.json。

不修改 CARGO_TARGET_DIR，不自动下载 Rust 工具链，不添加新插件。
