# 启动性能

- 原生 vim.pack 仍注册全部插件，已有插件可正常更新。
- Fidget 和自动 Hover 在首次启用 LSP 时加载。
- Conform 在首次保存需要格式化的文件、手动格式化或 :ConformInfo 时加载，保存时格式化仍是同步完成。
- Gitsigns 在打开具名普通文件、首次保存新文件或直接执行 :Gitsigns 时加载。
- Tree-sitter 不再每次启动扫描整套已安装解析器，只在真实文件类型出现时加载或安装对应解析器，Markdown、Quarto 和 R Markdown 会检查常用注入语言。
- 保留 Blink、Quarto、主题及 Dashboard 的关键初始化顺序；首次使用延迟模块可能略有加载开销。
- 不删除已有 parser 或插件，不改变运行代码、LSP、快捷键和格式化规则。

## 测量

在插件和 parser 已经安装完成后，分别测量空启动和打开实际文件：

    nvim --startuptime /tmp/nvim-empty.log +qa
    nvim --startuptime /tmp/nvim-file.log /path/to/example.cpp +qa
    tail -n 10 /tmp/nvim-empty.log
    tail -n 10 /tmp/nvim-file.log

多运行几次对比，首次安装/更新、缓存、文件系统及 LSP 初始化都会影响结果。+qa 测量的是退出前启动日志，不代表 LSP 完成索引的时间。
