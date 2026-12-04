# C/C++ LSP

C/C++ 的 clangd 按需启动，优先 PATH 中的 clangd，否则选择 /usr/bin/clangd-N 中版本号最高的可执行文件。仍使用 GCC/G++ 作为编译工具，并保留 clang-format。

Ubuntu: sudo apt install build-essential clangd clang-format

打开 .cpp 文件后执行 :set filetype?、:checkhealth vim.lsp、:LspInfo 检查 LSP。复杂工程建议提供 compile_commands.json。
