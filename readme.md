# Neovim 配置说明

&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;这是一个个人的 Neovim 配置，包含了常用插件、LSP 支持、Telescope/Fzf 文件查找、Git 操作、调试工具、快捷键和自定义命令，适合日常开发使用。  


---

## 一、安装 Neovim

1. macOS:

```bash
mkdir ~/bin/
cd ~/bin
wget https://github.com/neovim/neovim/releases/download/v0.12.6/nvim-macos-arm64.tar.gz
tar -vxf nvim-macos-arm64.tar.gz
ln -s nvim-macos-arm64/bin/nvim ./
```

2. Linux (Debian/Ubuntu):
    Linux 下一般不建议直接用APT安装NVIM，因为APT库的NVIM都是旧的版本，可能大部分插件都已经不支持了, 下面是直接下载Neovim官方编译好的版本方法

```bash
cd ~
mkdir bin #在家目录下创建bin目录，常用的Linux发行版会检测这目录是否存在，并会自动将其加入到PATH变量中
wget https://github.com/neovim/neovim/releases/latest/download/nvim-linux-x86_64.tar.gz
tar vxf nvim-linux-x86_64.tar.gz
ln -s nvim-linux-x86_64/bin/nvim ./
```

3. Windows:

- 推荐使用 [Neovim 官方发布版](https://github.com/neovim/neovim/releases)

4. Go（仅 `gitlab.nvim` 需要）：

   要求 Go ≥ 1.25.1。Go 的压缩包解压后是一个 `go/` 目录，和 Neovim 一样放到 `~/bin` 下，再把 `~/bin/go/bin` 加入 `PATH`。

   Linux (x86_64):

   ```bash
   cd ~
   mkdir -p bin
   wget https://go.dev/dl/go1.27.3.linux-amd64.tar.gz
   tar -C ~/bin -xzf go1.27.3.linux-amd64.tar.gz
   echo 'export PATH="$HOME/bin/go/bin:$PATH"' >> ~/.bashrc
   source ~/.bashrc
   ```

   macOS (Apple Silicon):

   ```bash
   cd ~
   mkdir -p bin
   curl -LO https://go.dev/dl/go1.27.3.darwin-arm64.tar.gz
   tar -C ~/bin -xzf go1.27.3.darwin-arm64.tar.gz
   echo 'export PATH="$HOME/bin/go/bin:$PATH"' >> ~/.zshrc
   source ~/.zshrc
   ```

   Intel Mac 把文件名换成 `go1.27.3.darwin-amd64.tar.gz`。验证：`go version` 输出 `go version go1.27.3 ...` 即可。

5. tree-sitter CLI（仅安装 / 更新 Treesitter parser 时需要）：

   本配置使用 `nvim-treesitter` 的 `main` 分支，安装或更新 parser 时会调用外部的 `tree-sitter` CLI。首次启动会按 `lua/plugins/treesitter.lua` 中的列表自动补齐缺失的 parser，因此需要该命令在 `PATH` 中。

   macOS（推荐，原生二进制，不依赖 Node）：

   ```bash
   # 之前用 npm 装过的话先卸载，否则会与 brew 的链接冲突
   npm uninstall -g tree-sitter-cli
   brew install tree-sitter-cli
   ```

   > 注意 Homebrew 的 `tree-sitter` 公式现在只包含库（`libtree-sitter`），CLI 需要单独安装 `tree-sitter-cli`。

   Ubuntu（apt，注意版本）：

   ```bash
   sudo apt install tree-sitter-cli   # 在 universe 源中
   tree-sitter --version              # nvim-treesitter main 要求 >= 0.26.1
   ```

   > Ubuntu 24.04 LTS 自带 0.20.8、26.04 LTS 自带 0.25.9，都低于要求的 0.26.1；目前只有 26.10 起的 0.26.11 满足要求。版本不够时改用下面的 Cargo 方式。

   Linux / 通用方式（Cargo，可装最新版）：

   ```bash
   cargo install tree-sitter-cli
   # 安装到 ~/.cargo/bin，确保该目录在 PATH 中
   ```

   也可以用 npm：`npm install -g tree-sitter-cli`，但上游不推荐这种方式：装出来是 Node 脚本，`PATH` 中必须有 `node` 才能运行。

   验证：`tree-sitter --version`。

---

## 二、使用方法

1. 克隆本配置：

```bash
git clone https://github.com/lysanderlyu/nvim-config ~/.config/nvim
cd ~/.config/nvim
```

不需要为远程 SSH 单独切换分支。配置启动时会检测 `SSH_CONNECTION` / `SSH_TTY` / `SSH_CLIENT`（以及没有 `DISPLAY` / `WAYLAND_DISPLAY` 的本地 Linux），命中后自动使用 OSC 52 共享剪贴板：复制走 OSC 52，粘贴读取 unnamed register，避免 OSC 52 的读请求阻塞 Neovim；本地会话仍使用系统剪贴板。

> 在 tmux 中使用 OSC 52 需要开启 `set -g set-clipboard on`，否则复制不会转发到外层终端。

2. 打开 Neovim：

```bash
nvim
```

3. Lazy.nvim 会自动安装插件  
4. 使用上述快捷键快速操作  
5. 本配置的说明没有覆盖vi/vim的基础按键的用法说明，如果在此配置文件找不到对应的说明，可以参考vi/vim 使用手册 [vi/vim 原生快捷键手册](https://vim.rtorr.com/) 
6. 如果想要查看当前可用的所有快捷键，只需按下Esc进入Normal模式，然后 空格+sk即可查看所有可用快捷键
![查看可用快捷键](http://106.55.165.251:9000/images/2026/01/118849ffeb2ba8084be46f63b51fa86a.png)
---

## 三、配置目录结构

```
~/.config/nvim
├── init.lua           # 主配置文件
├── lazy-lock.json     # Lazy.nvim 锁定文件
├── after/queries      # Treesitter 高亮补充（如 Device Tree 的 /delete-property/）
├── lua
│   ├── configs        # 各插件及 LSP 配置
│   ├── plugins        # 插件列表
│   └── utils          # 共享工具（目录搜索、剪贴板、Git 仓库定位等）
├── snips              # 代码片段
└── syntax             # 自定义语法文件
```

---

## 四、插件管理

- 使用 [Lazy.nvim](https://github.com/folke/lazy.nvim) 管理插件
- 常用插件：
  - `telescope.nvim` / `fzf-lua`：文件查找、模糊搜索
  - `nvim-lspconfig`：LSP 配置
  - `toggleterm.nvim`：终端管理
  - `nvim-dap`：调试工具
  - `statuscol.nvim`：状态栏和行号
  - `which-key.nvim`：快捷键提示
  - `soil.nvim`：快速格式化
  - `gitlab.nvim`：GitLab MR 浏览、评论、审批与合并（依赖 `nui.nvim`、`diffview-plus.nvim`）

---

## 五、快捷键说明
&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;&nbsp;Neovim支持用户自定义快捷键，但这些快捷键都是基础快捷键之外的快捷键，比如j，k，l，h这些快捷键依然是原生的Neovim快捷键这里不会覆盖。
> 需要注意的是，以下的快捷键是我自定义的快捷键，如果快捷键含有`<leader>`字眼，说明这个快捷键是空格开头的，需要先按空格再按后面的才会生效

### 1. 文本操作（搜索查询复制粘贴）

| 快捷键 | 功能 |
|--------|------|
| `<leader>;a` | 全选文本 |
| `vl` | 选中当前行（去掉首尾空格） |
| `N;y` | 复制 N 行到系统剪贴板 |
| `N;d` | 删除 N 行并复制到系统剪贴板 |
| `<leader>;g` | 删除 buffer 内所有包含最近一次复制文本的行（相当于 `:g/yank/d`，适合多词短语；多行复制时任意非空行匹配即删除）；从未复制过则提示 No yanked text 且不删除 |
| `<leader>;G` | 同 `<leader>;g`，但忽略大小写 |
| `';` | Visual模式下复制到系统剪贴板 |
| `;'` | 粘贴系统剪贴板内容 |
| `<leader>sb` | 在当前 buffer 内搜行，用 `"` 寄存器内容作为字面量（`\V`）预填搜索框；寄存器为空时提示 No yanked text |
| `<leader>sg` | 打开文本全局搜索框；Ctrl+y/Ctrl+Shift+y/Ctrl+c/Ctrl+p/Ctrl+o 同 ff |
| `<leader>ss` | 将当前`"`寄存器的文本进行全局搜索；快捷键同 sg |
| `<leader>sS` | 将当前`+`寄存器（也就是系统剪切板）的文本进行全局搜索；快捷键同 sg |
| `<leader>[0-9]ss` / `<leader>-[1-9]ss` | 同 `<leader>ss`，但从**当前 buffer 相对 workdir / nvim-tree 根**收窄（与树内 `[0-9]ss` / `-[1-9]ss` 同一套层级，不用 git 根）：`0ss` = 当前文件所在目录，`1ss` = workdir 下第 1 层，`-1ss` = 当前文件目录的父目录（`sS`/`sg`/`sd`/`ff`/`fF` 同理） |
| `<leader>sn` | 列出当前文件类型可用的代码片段（无需先输入关键字，选中后插入） |
| `<C-Space>` | Insert 模式下列出当前文件类型的代码片段（无需先输入关键字） |
| `tab` | Normal 模式下，按Tab会打开/折叠当前块 |
| `shift-tab` | Normal 模式下，按Shift+Tab会打开/折叠所有块 |
| `<leader>ty` | 使用谷歌翻译当前行 |
| `<leader>th` | 将当前 tab 左移一位 |
| `<leader>tl` | 将当前 tab 右移一位 |
| `T` | 使用谷歌翻译当前字 |
| `<leader>n<leader>tr` | 使用谷歌翻译n行 |

### 2. Tab 操作
Neovim 支持多开TAB，就像VScode多开文件一样

| 快捷键 | 功能 |
|--------|------|
| `<leader>tt` | 新建 tab |
| `<leader>tq` | 关闭 tab |
| `<leader>;0` | 跳转到最后一个 tab |
| `;N` | 跳转到第N个tab |
| `gt` / `gT` | 下一个 / 上一个 tab（Neovim 原生；原 `<leader>lt` / `<leader>ht` 已移除，`<leader>ht` 现用于 Haunt） |

### 3. 文件操作

| 快捷键 | 功能 |
|--------|------|
| `<leader>;w` | 保存 |
| `<leader>;q` | 关闭 |
| `<leader>C` | 拷贝当前文件到剪切板 |
| `<leader>cr` | 重命名当前文件 |
| `<leader>br` | 重新打开当前Buffer |
| `<leader>bR` | 重新打开所有Buffer |
| `<leader>;W` | 保存并关闭 |
| `<leader>;Q` | 强制关闭 |
| `<leader>;bo` | 关闭当前Buffer以外的所有Buffer |
| `<leader>;l` | 执行 `./build.sh` |
| `<leader>;r` | 删除文件中的 `\r` 字符 |
| `<leader>;d` | 使用 Neovim 自带的 diff（`:diffthis`）就地比较这两个文件窗口 |
| `<leader>;D` | 用 DiffBandit 打开这两个文件的 diff（左右两侧都可编辑，`u` 撤销编辑） |
| `<leader>;C` | 取消 diff 模式（`:diffoff!`） |
| `<leader>mt` | 使用Typora打开此markdown文件 |
| `<leader>mc` | 使用playwright渲染此markdown文件到PNG文件并打开 |
| `<leader>mi` | 在Markdown文件中插入目录(TOC) |
| `<leader>mu` | 更新Markdown目录(TOC) |
| `<leader>mr` | 移除Markdown目录(TOC) |
| `<leader>pi` | 将图片通过picgo上传至服务器并返回链接以供Markdown渲染(按p会将链接粘贴) |
| `<leader>Pi` | 将剪切板的图片放置当前Markdown同级目录并返回链接以供Markdown渲染(按P会将链接粘贴) |
| `<leader>so` | 打开大纲/函数/结构体/类/标题查询跳转窗口 |
| `<leader>ao` | 打开函数/结构体/类/标题浏览窗口 |
| `<leader>uo` | 全局显示/隐藏顶部函数/结构体/类上下文（默认关闭，本次 nvim 运行期间有效） |
| `<leader>ms` | 打开符号搜索(Namu) |
| `<leader>mp` | 打开工作区搜索(Namu) |
| `]f` | 定位到下一个函数 |
| `[f` | 定位到上一个函数 |

### 4. Telescope / Fzf 文件搜索

| 快捷键 | 功能 |
|--------|------|
| `<leader>sh` | 搜索帮助标签 |
| `<leader>/` | 当前缓冲区行的模糊选择（`Snacks.picker.lines`） |
| `<leader>km` | 查看所有快捷键 |
| `<leader>cm` | 查看所有命令 |
| `<leader>ff` | 全局文件搜索；Ctrl+y 复制 realpath，Ctrl+Shift+y 复制相对路径，Ctrl+c 复制文件到系统剪切板，Ctrl+p 粘贴到 nvim-tree 光标目录，Ctrl+o 用系统应用打开 |
| `<leader>[0-9]ff` / `<leader>-[1-9]ff` | 同 `<leader>ff`，相对 workdir / nvim-tree 根收窄（同树内 `[0-9]ff`）：`0ff` = 当前文件所在目录，`1ff` = workdir 下第 1 层，`-1ff` = 当前文件目录的父目录 |
| `<leader>sd` | Snacks 目录搜索：左栏 30% 搜目录，中栏 20% 目录树，右栏 45% 文件内容。Ctrl+j/k 在树中选文件，Ctrl+d/u 滚动文件预览，Ctrl+Enter 打开该文件，Ctrl+y/Ctrl+Shift+y/Ctrl+c/Ctrl+p 同 ff 的路径/文件拷贝粘贴，Ctrl+o 用系统应用打开，Ctrl+h/l 折叠/展开目录；Enter 仍在 nvim-tree 中打开选中目录（不切换工作目录） |
| `<leader>[0-9]sd` / `<leader>-[1-9]sd` | 同 `<leader>sd`，目录层级作用范围同上（相对当前 buffer） |
| `<leader>sD` | 搜索当前 Buffer 的诊断信息 |
| `<leader>fr` | 搜索最近打开的文件 |
| `<leader>fF` | 根据剪贴板内容过滤搜索文件 |
| `<leader>[0-9]fF` / `<leader>-[1-9]fF` | 同 `<leader>fF`，目录层级作用范围同上 |
| `<leader>fb` | 查看已打开的 Buffer；路径/文件快捷键同 `<leader>ff`（对有磁盘路径的 buffer 有效） |
| `<leader>fG` | Git 文件搜索 |
| `<leader>gf` | Git 文件搜索 |
| `<leader>:` | 查看命令历史 |
| `<leader>s"` | 搜索寄存器内容 |
| `<leader>sw` | 搜索光标下单词 |

### 5. Git 快捷键

| 快捷键 | 功能 |
|--------|------|
| `<leader>gs` | 打开 Git status, 可git add 和checkout 和reset |
| `<leader>go` | Git 状态总览窗口；`<C-g>s` stage 当前文件，`<C-g>u` unstage 当前文件，`<C-g>x` checkout 当前文件（不关闭窗口，均只作用于光标下文件）；Ctrl+y 复制 realpath，Ctrl+Shift+y 复制相对路径（Tab 多选时复制全部选中文件），Ctrl+o 用系统应用打开 |
| `<leader>gb` | Git 分支切换窗口 |
| `<leader>gS` | 以 DiffBandit 改动面板（commit panel）查看当前仓库改动（HEAD ↔ 工作区）：左侧列出改动文件（带暂存/未暂存标记），`j`/`k` 移动即在右侧预览该文件 diff；`<Tab>` stage/unstage 文件或 hunk，`<CR>` 聚焦 diff，`C` 回文件列表，`a` 文件操作，`cc` 提交信息窗口（`:w` 提交），`<leader>dg`/`<leader>dp` 或 `>>`/`<<` 应用当前 hunk，`q` 关闭 |
| `<leader>gz` | Git stash 当前文件 |
| `<leader>gSa` | Git stash 所有 |
| `<leader>gSp` | Git stash pop 恢复最近一次暂存 |
| `<leader>gcm` | Git commit 弹出提交窗口|
| `<leader>gp` | Git pull 拉取当前分支最新提交|
| `<leader>gP` | Git push 推送当前分支到Origin仓库 |
| `<leader>gl` | Git log 列表浏览模式查看 Git log（自动定位最近仓库） |
| `<leader>gL` | 用 DiffBanditGitLog 查看当前**整个仓库**的提交历史（不限定文件/目录；自动定位最近仓库，在 nvim-tree 中按光标下节点所在仓库；Enter 在 DiffBandit 中查看整个 commit）。显示 log 期间暂时关闭 Aerial，关闭 log 后自动恢复。需要只查看光标下文件/目录的历史时使用 nvim-tree 的 `gL` |
| `<leader>gbl` | Git blame 在文件侧边显示当前文件的Git blame信息 |
| `<C-CR>` | 普通文件中：打开当前行最近一次变更对应的 commit（新标签页）；Fugitive 界面内仍使用原生回车跳转 |
| `<leader>ga` | Git add Git添加当前文件 |
| `<leader>gA` | Git add Git添加所有修改 |
| `<leader>gco` | Git checkout Git恢复当前文件 |
| `<leader>gd` | Git diff：当前文件与 HEAD 比较（自动定位最近仓库） |
| `<leader>gD` | 弹出当前文件的提交历史，选择某次提交后与工作区 diff（自动定位最近仓库） |
| `<leader>gra` | 执行 Git reset --mixed |
| `<leader>grs` | 执行 Git reset --soft HEAD~1 |
| `<leader>grd` | 执行 Git reset --hard HEAD~1 |
| `<leader>gLa` | Git log 查看所有分支 |
| `<leader>gr` | Git reset --mixed 当前文件 |
| `<leader>grb` | 执行 Git rebase -i --fork-point |

> **Git 仓库定位**：`<leader>gd` / `<leader>gl` / `<leader>gL` / `<leader>gD` 以及 nvim-tree 的 `gl` / `go` 不会只使用 Neovim 当前工作目录。会先从当前文件（或光标下节点）向上查找最近的 `.git`，找不到再向下搜索子目录；如果文件或路径是软链接，会先解析 `realpath` 再查找目标文件所在的真实仓库。当找到的仓库不是当前工作目录时，会提示 `Git repo: ...`。

#### Gitsigns 代码块操作

| 快捷键 | 功能 |
|--------|------|
| `<leader>hs` | Stage 当前代码块 |
| `<leader>hr` | Reset 当前代码块 |
| `<leader>hS` | Stage 整个文件 |
| `<leader>hu` | Undo stage 代码块 |
| `<leader>hp` | 预览当前代码块 |
| `]h` | 跳到下一个代码块（差异点） |
| `[h` | 跳到上一个代码块（差异点） |
| `<leader>hb` | Blame 当前行 |

> `]h` / `[h` 是 buffer-local 映射，在 `:Gdiffsplit`、Diffview、DiffBandit 的差异窗口里同样可用。`]c` / `[c` 默认是 treesitter 的 class 跳转；在处于 `'diff'` 模式的窗口里会自动改用 Neovim 原生的差异点跳转。

#### DiffBandit 视图

文件夹对比（Git 文件夹视图：nvim-tree 目录上的 `gd`）打开后的快捷键：

| 快捷键 | 功能 |
|--------|------|
| `<CR>` / `o` | 打开选中的文件对比（DiffBandit 详情），或展开/折叠目录 |
| `<C-CR>` | 用 Neovim 自带的 diff（`:diffthis`）打开选中的文件对比；只存在于一侧的文件用空缓冲区表示 |
| `<Tab>` / `za` | 展开/折叠目录（`<Space>` 是 leader，视图内改由 `<Tab>` 触发展开，`za` 同样可用） |
| `zR` / `zM` | 全部展开 / 全部折叠 |
| `]c` / `[c` | 跳到下一个 / 上一个差异点（视图内为 buffer-local 映射，覆盖 treesitter 的 `]c` / `[c`）；单个文件 diff 里到最后一个差异点后再按 `]c` 会提示 "end of file; starting from the top" 并回到第一个差异点，在第一个差异点按 `[c` 对称跳到最后一个差异点并提示 "start of file; jumping to the last change"（不弹"打开下一个文件"窗口；多文件队列用 `]f` / `[f` 切文件） |
| `R` | 重新扫描并刷新对比 |
| `s` | 切换状态过滤 |
| `q` | 关闭对比 |

文件对比（详情）里，两侧都是真实文件缓冲区，可直接编辑；`<leader>dg` / `<leader>dp`（以及 `>>` / `<<`）把当前 hunk 从一侧复制到另一侧（作为普通编辑写入目标缓冲区，`u` 撤销，`:w` 才写盘；文件夹详情里保存后文件夹视图会自动刷新）：
`dg` 从另一侧取到当前侧，`dp` 把当前侧推到另一侧。文件只有一侧存在时仍使用只读的默认详情视图。

在 DiffBandit 的 commit / compare review 里：`<CR>` 聚焦 diff，`C` 回到文件列表，`]f` / `[f` 切换文件，`]c` / `[c` 跳转 hunk，`q` 关闭整个 review。review 是只读的，原来的 `<Space>` stage 键已移除，`<Space>` 仍然作为 leader 使用。

> `:DiffBanditFolderDiff {left} {right}` 只能对比本地路径。需要对比远程主机目录时，先用 `sshfs user@host:/path ~/mnt/remote` 挂载远程目录，或先 `rsync -a --delete user@host:/path/ /tmp/remote-snapshot/` 同步一份快照，再对本地副本做文件夹对比。

普通目录对比（`:DiffBanditFolderDiff {left} {right}`，或在 nvim-tree 中用 `b` 标记 A/B 两个目录后 `:DiffBanditMarked`）是 commit panel 那种布局：左侧列出有差异的文件（`M` 内容不同，`A` 只在右目录，`D` 只在左目录，`R` 改名：内容相似度 ≥50% 时把左侧的删除文件和右侧的新增文件配对成 `旧名 → 新名`，规则类似 `git -M`，文本按行字节相似度计算，单文件上限 5MB），右侧显示选中文件的 diff，在左侧列表里 `j` / `k` 移动即可预览（50ms 防抖，不用按回车；左侧列表显示相对行号）：

| 快捷键 | 功能 |
|--------|------|
| `j` / `k` | 在左侧文件列表移动并向右侧预览该文件；支持 count，`5j` / `3k` 一次跳过 5 / 3 个文件（自动跳过目录/分组行） |
| `<CR>` | 聚焦右侧 diff |
| `<C-t>` / `<C-v>` / `<C-s>` | 新 tab / 垂直分屏 / 水平分屏打开左侧选中的文件（定位到当前 hunk，同 `gf`） |
| `C` | 从 diff 回到左侧文件列表 |
| `J` / `K` | 光标留在列表，把预览的 diff 向下 / 向上滚半页 |
| `]c` / `[c` | 预览里跳到下一个 / 上一个 hunk |
| `]f` / `[f` | 下一个 / 上一个文件 |
| `t` | 文件列表在平铺 / 目录树之间切换 |
| `R` | 重新扫描两个目录并刷新列表 |
| `q` | 关闭 |

两侧都存在的文件可直接编辑，`<leader>dg` / `<leader>dp`（以及 `>>` / `<<`）复制 hunk，`:w` 写盘；只在一侧存在的文件缺失的一侧为空；改名行左侧显示旧文件、右侧显示新文件。原来的左树 / 右树双栏文件夹对比仍可用 `:lua require("diffbandit").folder_diff("左目录", "右目录")` 打开（同样按内容相似度把改名文件配成一行，gutter 显示 `R`）；Git 文件夹视图（nvim-tree 的 `gd`）不受影响，也支持同样的改名配对。

DiffBandit 的所有视图里关闭了 snacks 的平滑滚动（跳转直接落位，不再逐行动画），并且窗格切回时不会重复做 LSP 初始化，`]c` / `[c` 在左侧列表和 diff 窗格里都即时生效；其他窗口的平滑滚动不受影响。

普通目录对比扫描默认跳过预设组里的文件：`git`（`.git` 目录及 `.gitignore` / `.gitattributes` / `.gitmodules` / `.gitkeep` / `.mailmap`）、`binary`（`.o .a .so .ko .bin .img .elf .lib .dll .exe .pyc .pyo .class .jar`）、`build`（`node_modules` / `__pycache__` / `.venv` / `.pytest_cache` 目录及 `.mod .mod.c .cmd .d .map .log`）、`docs`（`.pdf .doc .docx .xls .xlsx .ppt .pptx`，纯文本 `.md` / `.rst` / `.txt` 不忽略）、`media`（图片/音视频后缀）、`temp`（`.DS_Store`、`Thumbs.db`、`.swp .swo .tmp .bak .orig .rej`）。分组定义在 `lua/utils/diffbandit_dirqueue.lua` 的 `M.ignore_groups`，默认启用 `binary` / `build` / `docs` / `media` / `temp`（`M.ignore_enabled`）；`git` 组另算：左右任一目录向上能找到 `.git`（处于 git 仓库内）时自动开启，非 git 目录不开（`M.ignore_overrides` 存运行时开关）；`M.ignore_dirs` / `M.ignore_suffix` 可加一次性条目，`.git` 目录始终跳过。运行中可用 `:DiffBanditIgnore` 查看各组状态（`✓` 已开启、`○` 未开启），`:DiffBanditIgnore docs` 切换某一组（当前目录对比面板会自动重扫），Tab 可补全组名（补全列表只显示组名，状态看 `:DiffBanditIgnore` 的无参数输出）；等价于 `:lua require("utils.diffbandit_dirqueue").ignore("docs")` 后按 `R`。被忽略但有差异的文件不丢弃：排在左侧列表末尾，行首用 `⊘` 并灰显，可以照常预览和跳转。

Git 改动面板（`<leader>gS`、`:DiffBanditGitFolder`，nvim-tree 目录上的 `gS` 只看该目录）也是同样的左侧文件列表 + 右侧预览布局（DiffBandit 的 commit panel）：左侧按「Changes / Unversioned Files」分组并标出暂存状态（`□` 未暂存、`◧` 部分暂存、`▣` 已暂存），左侧列表显示相对行号，`j` / `k` 移动即预览；此面板额外支持暂存与提交：

| 快捷键 | 功能 |
|--------|------|
| `j` / `k` | 文件列表移动并预览右侧 diff；支持 count，`5j` / `3k` 一次移动 5 / 3 个文件（自动跳过目录/分组行） |
| `<Tab>` | 文件列表里 stage / unstage 选中文件；diff 里 stage / unstage 当前 hunk；提交信息窗口里切换 amend |
| `x` | checkout 选中文件：`git checkout -- <file>`，丢弃未暂存修改 / 恢复已删除文件（会先确认）；已有暂存改动时仍按 git checkout 语义只还原工作区，文件没有未暂存改动会提示用 `<Tab>` unstage；未跟踪文件提示用 `a` 删除或忽略 |
| `<CR>` / `C` | 聚焦 diff / 回到文件列表 |
| `<C-t>` / `<C-v>` / `<C-s>` | 新 tab / 垂直分屏 / 水平分屏打开左侧选中的文件（定位到当前 hunk，同 `gf`） |
| `a` | 文件操作（discard、delete、ignore 等） |
| `cc` | 聚焦提交信息窗口，`:w` 提交 |
| `>>` / `<<`、`<leader>dg` / `<leader>dp` | 复制当前 hunk 到右侧 / 左侧 |
| `R` / `t` / `q` | 刷新、平铺/树切换、关闭 |

在 Git Status 界面时：<leader>gs 打开Git Status的交互界面时的快捷键

| 快捷键 | 功能 |
| -------------- | --------------- |
| `s` | Stage当前光标下的文件 |
| `u` | Unstage当前光标下的文件 |
| `U` | Unstage所有文件 |
| `X` | checkout光标下的文件 |
| `=` | 粗略显示当前光标下文件的变更内容 |
| `dv` | 新建两个横向窗口显示当前光标下文件的详细差异 |
| `ds` | 新建两个竖向窗口显示当前光标下文件的详细差异 |
| `cc` | 提交当前Stage区内容 |
| `cw` | 修改上一次提交的提交提示信息 |
| `ca` | 修改上一次提交的提交提示信息并可追加遗漏的更改至该提交上 |


#### GitLab MR 评审（gitlab.nvim）

需要个人访问令牌（PAT），权限至少包含 `api` scope：放在环境变量 `GITLAB_TOKEN`；自建实例再设置 `GITLAB_URL`。也可以在项目根目录放 `.gitlab.nvim`（`auth_token=...`、`gitlab_url=...`），该文件优先于环境变量。

| 快捷键 | 功能 |
|--------|------|
| `<leader>gm` / `glc` | 选择 MR 进入评审 |
| `<leader>gR` / `glS` | 评审当前分支对应的 MR |
| `glA` | 批准 MR |
| `glR` | 撤销批准 |
| `glM` | 合并 MR 并关闭 |
| `glC` | 为当前分支创建 MR |
| `glD` | 切换草稿/实时模式 |
| `glP` | 发布所有草稿评论 |
| `gld` | 打开/关闭讨论窗口 |
| `glo` | 在浏览器打开 MR |
| `glp` | 查看 pipeline 状态 |
| `glrr` | 在服务端 Rebase 并刷新 |
| `g?` | 显示 GitLab 快捷键帮助 |

在讨论树中：`r` 回复、`-` 解决/取消解决、`e` 编辑、`dd` 删除、`o` 跳到文件位置、`b` 在浏览器打开。在评审 diff 中：`c` 评论、`s` 建议、`a` 跳回讨论树。

> `<leader>gm` / `<leader>gR` 是本配置添加的入口；`gl*` 是插件自带的全局快捷键，插件加载（VeryLazy）后生效。首次使用会在 `~/.local/share/nvim/gitlab.nvim/bin/server` 编译本地 Go server，需要 Go ≥ 1.25.1。如果本机没有 Go 或版本过低，插件会自动禁用，启动时不会提示 unhealthy。


### 6. LSP

| 快捷键 | 功能 |
|--------|------|
| `<leader>ld` | 显示当前光标下的诊断信息 |
| `[d` | 上一个诊断信息 |
| `]d` | 下一个诊断信息 |
| `<leader>ll` | 已列表显示所以的ERROR和WARN |
| `<leader>li` | 显示Implementation |
| `<leader>la` | 显示当前符号的可用操作 |
| `<leader>ls` | 查找定义 |
| `<leader>lS` | 自定义输入查找符号定义 |
| `<leader>lr` | 查找引用 |
| `<leader>ln` | 重命名 |
| `K` | 悬浮窗口显示光标下变量或函数信息 |

### 7. 调试 (nvim-dap)

| 快捷键 | 功能 |
|--------|------|
| `<leader>5` | 开始 / 继续 |
| `<F10>` | 单步跳过 |
| `<F11>` | 单步进入 |
| `<F12>` | 单步跳出 |
| `<leader>b` | 切换断点 |
| `<leader>B` | 设置条件断点 |
| `<leader>dap` | 打开 REPL |
| `<leader>dr` | load, reset, halt 然后 continue 到第一个断点处 |
| `<leader>du` | UI调试界面开/关 |
| `<leader>dc` | 退出调试并关闭UI |

### 8. 文件Exploer侧边栏

| 快捷键 | 功能 |
|--------|------|
| `<leader>db` | 打开主页 |
| `<leader>e` | 打开文件管理器 |
| `<leader>ge` | 打开Git变更文件浏览器侧边栏 |
| 以下快捷键是在文件浏览侧边栏中才能使用的快捷键 | |
| `C-k` | 显示光标下文件的基本信息 |
| `c` | 复制当前光标下的文件 |
| `C` | 复制当前光标下的文件到系统剪切板 |
| `p` | 粘贴当前光标下的文件，尽量将光标移动到你想粘贴到的位置再按 |
| `x` | 剪切当前文件 |
| `d` | 删除当前文件 |
| `y` | 复制当前文件名 |
| `Y` | 复制当前文件相对路径 |
| `gy` | 复制当前文件绝对路径 |
| `gl` | Git log 查看光标下文件或目录的提交历史（自动定位最近仓库 / 软链接真实路径）；Enter 打开该文件 diff，Ctrl+Enter 打开整个 commit |
| `gL` | 用 DiffBanditGitLog 查看光标下文件或目录的提交历史（同样自动定位最近仓库 / 软链接真实路径，文件会跟随重命名）；Enter 在 DiffBandit 中以该文件/目录为范围查看 commit。显示 log 期间会暂时关闭 Aerial，关闭 log 后自动恢复 |
| `go` | Git status 查看光标下目录（文件则取其父目录）的变更，与 `<leader>go` 同一窗口；仅列出该目录下的文件（自动定位最近仓库 / 软链接真实路径）；Ctrl+y 复制 realpath，Ctrl+Shift+y 复制相对路径（Tab 多选时复制全部选中文件），Ctrl+o 用系统应用打开 |
| `gd` | 用 DiffBandit 查看光标下节点相对最近仓库的 Git diff：文件打开普通 diff；目录打开递归文件夹视图，左侧为最近提交（HEAD）的文件，右侧为当前工作区文件，改动行在 gutter 标记（自动忽略 `.git` 与 gitignore 路径；自动定位最近仓库 / 软链接真实路径） |
| `b` | 把光标下的文件/目录标记为 Diff A（第一次按）或 Diff B（第二次按），左侧符号栏显示 `A` / `B`；再按一次取消，已标满时替换 B。标记两个路径后运行 `:DiffBanditMarked` 对比（目录→文件夹对比，文件→文件对比），`:DiffBanditMarkClear` 清除标记 |
| `C-g s` / `C-g u` | stage / unstage 光标下的文件或目录（目录则作用于其下所有文件；自动定位最近仓库 / 软链接真实路径） |
| `C-g x` | checkout 光标下的文件或目录，丢弃未暂存的修改 |
| `O` | 用 oil.nvim 打开光标下的目录（文件则打开其父目录并把光标停在该文件上）：目录当缓冲区编辑，改名就是改文本、`dd` 删一行、写一行就是新建，`:w` 才真正执行，不保存退出没有变化。oil 里 `-` 上级目录、`<C-p>` 预览、`g.` 显示隐藏文件、`g?` 看键位表、`<C-c>` 关闭回原窗口。也可直接用命令 `:Oil [目录]`（`:Oil --float` 浮动窗），`nvim .` / `:e <目录>` 现在也直接进 oil |
| `sd` | 在光标下的文件夹中搜索子目录；左 30% / 中 20% 目录树 / 右 45% 文件预览。Ctrl+j/k 选择文件，Ctrl+d/u 滚动文件预览，Ctrl+Enter 打开文件，Ctrl+y 复制 realpath，Ctrl+Shift+y 复制相对路径，Ctrl+c 复制文件到系统剪切板，Ctrl+p 粘贴到 nvim-tree，Ctrl+o 用系统应用打开，Ctrl+h/l 折叠/展开目录；Enter 跳转并展开（不切换工作目录） |
| `[0-9]sd` | 同 `sd`，但按项目根到光标路径的目录层级：`0sd` = 当前节点目录，`1sd` = 根下第 1 层目录 |
| `ff` | 在光标下的文件夹中搜索文件（文件则取其父目录），与 `<leader>ff` 同一窗口；Ctrl+y/Ctrl+Shift+y/Ctrl+c/Ctrl+p/Ctrl+o 同上 |
| `[0-9]ff` | 同 `ff`，目录层级作用范围同上（`0ff` = 当前节点目录） |
| `fF` | 用 `"` 寄存器内容预填搜索框，在光标下的文件夹中搜索文件，与 `<leader>fF` 同一窗口；Ctrl+y/Ctrl+Shift+y/Ctrl+c/Ctrl+p/Ctrl+o 同上 |
| `[0-9]fF` | 同 `fF`，目录层级作用范围同上（`0fF` = 当前节点目录） |
| `sg` | 在光标下的文件夹中打开文本搜索框（文件则取其父目录），与 `<leader>sg` 同一窗口；Ctrl+g 切换 live grep，Ctrl+r 切换忽略文件；Ctrl+y/Ctrl+Shift+y/Ctrl+c/Ctrl+p/Ctrl+o 同 ff |
| `ss` | 将当前 `"` 寄存器的文本在光标下的文件夹中全局搜索（文件则取其父目录），与 `<leader>ss` 同一窗口；快捷键同 sg |
| `[0-9]ss` | 同上，但按**项目根到光标路径**的目录层级搜索：`0ss` = 当前节点目录，`1ss` = 根下第 1 层目录，`2ss` = 第 2 层，以此类推 |
| `-[1-9]ss` | 从当前文件/目录**向上** N 层：`-1ss` = 父目录，`-2ss` = 祖父目录（朝项目根） |
| `sS` | 将当前 `+` 寄存器（系统剪切板）的文本在光标下的文件夹中全局搜索（文件则取其父目录），与 `<leader>sS` 同一窗口 |
| `[0-9]sS` / `[0-9]sg` | 同 `sS` / `sg`，目录层级作用范围同上 |
| `-[1-9]sS` / `-[1-9]sg` / `-[1-9]sd` / `-[1-9]ff` / `-[1-9]fF` | 同对应操作，但从当前节点向上 N 层 |

### 9. 其他功能

| 快捷键 | 功能 |
|--------|------|
| `<leader>dt` | 查看 DTB 文件的 DTS 展开 |
| `<leader>ds` | 使用本地反汇编器将ELF文件展开查看Symbol |
| `<leader>da` | 使用本地反汇编器将ELF文件展开查看Assemble |
| `<leader>di` | 编译 D2 图并打开 |
| `<leader>ac`, `<leader>ae`, `<leader>a{` | 对齐 N 行注释、等号、花括号 |
| `<leader>cn` | 复制当前文件绝对路径 |
| `<leader>sc` | 在窗口**下方**打开终端（toggleterm 1 号，horizontal） |
| `<leader>rp` | 运行当前 Python 文件（toggleterm 3 号，底部；解释器顺序：项目 pyright 配置 → 最近 `.venv`/`venv` → `~/.venvs/pyright-fallback`，与 pyright 一致） |
| `<leader>sC` | 在窗口**右侧**打开终端（toggleterm 2 号，vertical，宽 80 列） |
| `<leader>cp` | 编译当前的Plantuml文件并打开生成的PNG |
| `<leader>cP` | 编译当前的Plantuml文件到PNG但不打开 |
| `<leader>pt` | 将当前的Puml文件用浏览器预览/停止预览 |
| `<leader>ps` | 将当前的Puml文件保存为其它格式，默认是png |
| `<leader>v` | 进入ASCII画图模式 |
| `<leader>op` | 使用系统应用打开当前文件 |
| `<leader>oo` | 在 Obsidian 中打开当前笔记 |
| `<leader>cd` | 切换工作目录 |
| `<leader>dg` | diffget 获取修改 |
| `<leader>dp` | diffput 推送修改 |

#### PlantUML 内联渲染

markdown 里的 plantuml 围栏代码块由 snacks.image 调 `plantuml -tpng` 渲染成图，内嵌在代码块下方；转换结果缓存在 `~/.cache/nvim/snacks/image/`。直接打开 `*.puml` 文件（filetype `plantuml`）会把每个 `@startuml … @enduml` 块分别渲染成图，显示在该块 `@startuml` 那行下面（源码保持原样可编辑；同一文件里有多个块时每张图都会显示）；输入时不重复编译，`:w` 保存后按新内容重新生成，缓存源文件/PNG 在 `~/.cache/nvim/snacks/image/puml/`。`skinparam dpi` 只影响 PNG 像素密度，内嵌显示是按窗口等比缩放的，改 dpi 不会让图里的字相对变大；特别大的图（节点多）建议拆成多个 `@startuml` 块，或用 `<leader>pt` 浏览器预览 / `<leader>cp` 外部查看器放大看。需要终端支持 kitty graphics（Ghostty）且用的是本配置的 snacks.image；如果图没出现先确认在 Ghostty 里打开、以及 `plantuml` 在 `PATH` 中。

#### Haunt 行内注释

注释以 ghost text 显示在代码行尾，内容保存在文件之外（按 git 分支区分，默认显示在行尾）。

| 快捷键 | 功能 |
|--------|------|
| `<leader>ha` | 为当前行 / 选区添加或编辑注释 |
| `<leader>ht` | 显示 / 隐藏当前行的注释 |
| `<leader>hd` | 删除当前行的注释 |
| `<leader>hn` / `<leader>hN` | 跳到下一条 / 上一条注释 |
| `<leader>hl` | 打开注释列表（picker） |
| `<leader>hq` | 把注释发送到 quickfix |

`<leader>hl` 列表内（与其它 picker 一致）：`Ctrl+y` 复制 realpath，`Ctrl+Shift+y` 复制相对路径，`Ctrl+c` 复制文件对象（可在 nvim-tree 中粘贴），`Ctrl+o` 用系统应用打开，`Ctrl+v` / `Ctrl+s` 垂直 / 水平分屏打开，`Ctrl+t` 新 tab 打开；分屏和 tab 会定位到注释所在行。

#### UI 开关 (Snacks Toggle)

| 快捷键 | 功能 |
|--------|------|
| `<leader>us` | 拼写检查开关 |
| `<leader>uw` | 自动换行开关 |
| `<leader>uL` | 相对行号开关 |
| `<leader>ud` | 诊断信息开关 |
| `<leader>ul` | 行号显示开关 |
| `<leader>uc` | Conceal 等级开关 |
| `<leader>uT` | Treesitter 高亮开关 |
| `<leader>ub` | 深色/浅色背景切换 |
| `<leader>uh` | Inlay hints 开关 |
| `<leader>ui` | 缩进线开关 |
| `<leader>uD` | Dim 开关 |

#### Rust 开发

| 快捷键 | 功能 |
|--------|------|
| `<leader>rb` | Cargo build |
| `<leader>rr` | Cargo run |
| `<leader>rt` | Cargo test |
| `<leader>rc` | Cargo clean |
| `<leader>rf` | RustFmt 格式化 |

> 以下快捷键是进入venn画图模式时所使用

| 快捷键   | 功能    |
|--------------- | --------------- |
| J   | 竖线往下   |
| K   | 竖线往上   |
| L   | 竖线往右   |
| H   | 竖线往左   |


以下是venn模式下画图例子:

```plain
┌───────────────────────┐
│   ┌──────────────┐    │
│   │              │    │
│   │   venn test  │    │
│   │              │    │
│   └──────────────┘    │
└───────────────────────┘

```

## 六、自定义命令

- `:D2`：编译当前 D2 文件为 PNG 并打开
- `:DiffBanditMarked`：对比 nvim-tree 中用 `b` 标记的 A/B 两个路径（目录用文件列表 + 预览的目录对比，文件用文件对比）
- `:DiffBanditFolderDiff`：对比两个本地目录，左侧文件列表，`j`/`k` 移动即在右侧预览 diff（同 `:DiffBanditMarked` 标记两个目录）
- `:DiffBanditMarkClear`：清除 nvim-tree 中的 A/B 标记
- `:DiffBanditGitFolder`：以 DiffBandit 改动面板查看当前仓库改动（HEAD ↔ 工作区，左侧文件列表 + 右侧预览），等同 `<leader>gS` 的只读命令入口；`DiffBandit` 自身的 `:DiffBanditGit` 保持上游行为
- Git / DTB / 对齐命令均绑定快捷键

---

## 七、代码片段

这个是用来配合补全功能来使用的片段快捷插入功能

放在 `snips/` 目录中，支持不同语言。不想先输入关键字时，可在 Insert 模式按 `<C-Space>`，或在 Normal 模式按 `<leader>sn`，会列出当前文件类型全部可用片段。

- `snips/package.json` + `snips/snippets/`：friendly-snippets 风格的 VS Code JSON 片段；`lua/plugins/luaSnip.lua` 的 `from_vscode.lazy_load` 按 `package.json` 里 `contributes.snippets` 的清单登记加载，新增 JSON 片段文件要同步登记
- `snips/snippets/dts.json`：Device Tree 片段。打开 `.dts` / `.dtsi` / `.dtso` 后可用：
    - `delprop` / `delete-property` → `/delete-property/ property-name;`
    - `delnode` / `delete-node` → `/delete-node/ node-name;`
    - `omit` → `/omit-if-no-ref/ node-name;`
    - `dtso` → overlay 头（`/dts-v1/;` + `/plugin/;` + `&label { }`）
    - `node` → 带 `compatible` / `reg` / `status` 的节点
    - `labelnode` / `lnode` → 带 label 的节点（`label: node@addr { ... }`）
    - `i2cdev` / `i2cnode` → `&i2cN { dev@addr { compatible / reg / interrupts / status } }`
    - `pinctrlgrp` / `pinctrl` → RK 风格 `xxx_grp: xxx-grp { rockchip,pins = <...>; }`
    - `pinctrlprop` → `pinctrl-names` + `pinctrl-0` 属性对
    - `interrupts` / `irq`、`clocks` / `clk`、`resets` / `rst`、`gpios` / `gpio`
    - `status` / `st` → `status = "okay"` / `"disabled"`（choice 节点，按 `<C-l>` 切换）
    - `regulatorfixed` / `regfixed` → `regulator-fixed` 节点
    - 其它：`dts-v1`、`dtsinclude`、`incbin`、`bits`、`memreserve`、`fragment` / `overlay`
    - 片段快捷键：Insert 模式 `<C-l>` 展开/跳到下一占位符；如果当前是 choice 节点（如 `status` 的 okay/disabled），`<C-l>` 改为切换选项；`<C-j>` / `<C-k>` 前后跳位，`<C-e>` 退出片段
- `snips/c.lua`：C 语言 Lua 片段（由 `configs/init.lua` 的 `from_lua.load` 加载）
    当你打开的是C语言文件，并输入`fn1` 或者 `fn2` 然后回车，就会自动插入预定好的片段：
    ```c
    /**
     * SECTION: section_name
     * @title: Title
     * @short_description: Short description
     * @param param1 
     * @return: 
     */
    void func_name(param1) {
    }
    ```
- 其它语言的 Lua 片段可在 `snips/` 下新建 `<filetype>.lua`（如 `c.lua` 对应 `c` 文件类型）

---

## 八、自定义语法

- 放在 `syntax/` 目录，例如 `tshark.vim` 这个是我用来高亮一些NVIM不支持高亮的特殊文件类型
- Device Tree（`.dts` / `.dtsi` / `.dtso`）的 dtc 指令高亮放在 `after/queries/devicetree/highlights.scm`，会把 `/delete-property/`、`/delete-node/`、`/omit-if-no-ref/`、`/plugin/`、`/bits/`、`/incbin/` 等显示为关键字

---

## 九、AI 助手


| 快捷键   | 功能    |
| -------------- | --------------- |
| `<leader>cg` | 打开AI聊天窗口 |
| `<leader>cG` | 打开AI聊天窗口 (DeepSeek) |
| `<leader>ca` | 打开AI操作菜单 |
| `<leader>ai` | 打开AI聊天输入框 |


- 这个使用的是CodeCompanion插件的AI客户端，如果想要接入其他AI的API，可以在插件中设置

![配置其他AI接口](http://106.55.165.251:9000/images/2026/02/767d0f44a233d1d745d3f473bd7503cb.png)

- 这个插件的路径为：`lua/plugins/codecompanion.lua`

----------

## 十、备注


- 本配置适合 macOS / Linux / Windows  
- 推荐配合 `git`, `rg`, `bat`, `fzf` 等工具
- 使用 `gitlab.nvim` 需要安装 Go（≥ 1.25.1），并设置 `GITLAB_TOKEN`
- 图片上传 `<leader>pi` 需要 `picgo`（picgo-core）；`picgo` 不在 `PATH` 中时该插件会自动禁用
- 如果启动时出现 `E1568: Terminal did not respond to DSR request for 'background' color`（常见于 SSH / tmux 或响应较慢的终端），在启动 Neovim **之前**设置 `NVIM_NOTTYFAST=1`，例如写入对应机器的 `~/.zshrc` 或 `~/.bashrc`：`export NVIM_NOTTYFAST=1`。这会跳过终端查询，建议同时显式设置 `background`  
- 可以根据自己的习惯修改 `lua/plugins/` 或 `lua/configs/` 中的配置
- `Keymaps.lua`文件中并不是包含所有的快捷键映射，独立的插件文件比如`lua/plugins/fzf-lua.lua`插件文件也有自己的快捷键映射，但不是放在`keymaps.lua`文件中
- Obsidian 笔记库按以下顺序自动查找：环境变量 `$OBSIDIAN_VAULT` → `~/Notes` → `~/notes` → `~/Documents/Notes`；都找不到时不会加载 obsidian.nvim，配置仍可正常使用

