# 编程文本对象与 C++ LSP

mini.ai 已包含在 mini.nvim 中，不安装额外插件。保留默认的 a/i 前缀，下一对象为 an/in，上一对象为 al/il。

| 文本对象 | 示例 |
| --- | --- |
| 函数调用 | vif / vaf |
| 参数 | cia / daa |
| 函数定义 | viF / daF |
| 类或结构体（语言支持时） | vac / vic |
| 条件、循环 | vao / vio |

自定义 Tree-sitter 查询覆盖 C、C++、Python、R 和 Lua；类对象适用于 C、C++ 和 Python。内层范围按语法节点确定，例如 C/C++ 函数体包含花括号。其他语言继续使用 mini.ai 内置通用文本对象。Quarto 注入语言是否可用取决于对应 parser 和注入查询。

C/C++ 的 clangd 按需启动，优先 PATH 中的 clangd，否则选择 /usr/bin/clangd-N 中版本号最高的可执行文件。仍使用 GCC/G++ 作为编译工具，并保留 clang-format。

Ubuntu: sudo apt install build-essential clangd clang-format

打开 .cpp 文件后执行 :set filetype?、:checkhealth vim.lsp、:LspInfo 检查 LSP。复杂工程建议提供 compile_commands.json。
