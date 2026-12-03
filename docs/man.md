# Linux / WSL：man 手册阅读

使用 Neovim 内置的 `:Man`，不需要额外的 man 插件。手册缓冲区隐藏行号和诊断栏，支持软换行、原生章节折叠与目录导航。

## 终端默认阅读器

将以下内容加入 `~/.bashrc` 或 `~/.zshrc`（不影响其他 pager）：

```bash
export MANPAGER='nvim +Man!'
```

Fish 用户可执行 `set -Ux MANPAGER 'nvim +Man!'`。

重新打开 shell 后，`man git`、`man 3 printf` 等命令会使用 Neovim。若只想临时使用，可运行 `MANPAGER='nvim +Man!' man git`。

## Neovim 中使用

| 命令 / 快捷键 | 功能 |
| --- | --- |
| `:Man git` | 打开手册 |
| `:Man 3 printf` | 指定章节 |
| `Space s m` | Telescope 模糊搜索所有章节（需 man 和 apropos） |
| `gO` / `Space o` | 手册目录 |
| `K` / `Ctrl-]` | 查看手册引用 |
| `Ctrl-o` | 返回 |
| `/`、`n`、`N` | 搜索 |
| `za`、`zM`、`zR` | 切换折叠、全部折叠、全部展开 |
| `q` | 关闭手册窗口 |

如果搜索结果为空，可检查 `apropos git`，必要时按发行版说明运行 `sudo mandb` 更新索引。

## 简明示例（可选）

使用发行版包管理器安装 tealdeer 后，运行 `tldr --update` 初始化缓存，再通过 `tldr tar` 等命令查看简明用法。完整手册仍由 man 提供。
