# AGENTS.md —— Hermes Agent macOS 离线安装包排障手册（给 AI 助手读）

> 包版本 @@PACK_VERSION@@（@@ARCH@@），源码 @@PACK_COMMIT_SHORT@@，构建 @@BUILD_DATE@@。
> 读者：Claude Code / Codex / Cursor 等能执行命令的 Agent。用户让你「帮我装好 Hermes」或「装不上了」时按本文处理。

## 0. 规则

- 先跑 `bash diagnose.sh`，读 `logs/diagnose-*.txt` 和最新的 `logs/install-*.log`，再动手。
- 一次只改一个变量，改完重跑 `bash install-offline.sh --no-setup`（幂等：已完成的部分不会重来）。
- `hermes setup`（填 API Key）是交互式的，留给用户自己在新终端运行；不要索要或代填密钥。
- 红线：不关 SIP / Gatekeeper 全局开关（`spctl --master-disable` 禁用）、不 `sudo` 跑安装脚本、不删 `~/.hermes`（里面有 `.env` 密钥和会话）、不把 `.env` 内容贴到任何地方、不从来路不明的地方下载替代文件、不跳过 SHA256 校验。

## 1. 安装包做了什么

| 官方阶段 | 本包的加速 |
|---|---|
| prerequisites（git、curl） | git 用系统的「命令行开发者工具」；没有就弹 Apple 安装窗并等待（苹果 CDN 国内可用） |
| repository（克隆源码 + 查最新版） | 源码在 `seed/hermes-agent-git.zip`，本地解压检出；`config.yaml` 锁 stable 通道，不再联网查版本 |
| venv（uv + 引导 Python） | uv、引导 Python 都在包里（file:// 镜像），失败依次回落 npmmirror、官方 |
| python-deps（PM 装依赖） | PM 的下载缓存 `~/.hermes/tools/fetch-<sha256>/` 已预置；Python 包走 `PIP_INDEX_URL` 国内镜像 |
| products（命令、前端、浏览器） | Node、pnpm、Chromium、ffmpeg 等已预置；npm 走 npmmirror |
| setup / gateway | `--non-interactive` 跳过，装完由用户自己 `hermes setup` |

关键路径：安装目录 `~/.hermes/hermes-agent`，命令 `~/.local/bin/hermes`，依赖仓 `~/.hermes/tools`，官方日志 `~/.hermes/logs/install.log`，包日志 `./logs/`。

## 2. 错误码

| 码 | 含义 | 处理 |
|---|---|---|
| E01-OS | 不是 macOS，或低于 macOS 12 | 升级系统；Linux 用官方 install.sh |
| E02-ARCH | 包和芯片不匹配 | Apple 芯片（M1–M5）用 arm64 包，Intel 用 x64 包；`sysctl -n hw.optional.arm64` 为 1 就是 Apple 芯片 |
| E03-DISK | 剩余空间不足 6 GB | 清理磁盘 |
| E04-PACK / E05-SEED | 包不完整或文件损坏 | 重新下载、完整解压（不要只拷出脚本） |
| E10-UV | uv 无法运行 | 见 §3.1 隔离标记；企业管控电脑可能禁止运行未签名程序，请 IT 放行 |
| E11-GIT | 没有可用 git | 见 §3.2 |
| E12-PY | 引导 Python 三个来源都失败 | 看日志里 uv 的报错；多半是网络或代理，见 §3.3 |
| E20-DIR | `~/.hermes/hermes-agent` 存在但不是 Hermes | 请用户确认后把它改名挪走（不要直接删） |
| E21-SRC | 源码解压/检出失败 | 磁盘、权限；`ls -la ~/.hermes` 看属主是不是当前用户 |
| E30-OFFICIAL | 官方安装器失败 | 日志里最后一个 `✗` 行是原因，对照 §3 |
| E40-VERIFY | 装完找不到 hermes | 看 `~/.hermes/hermes-agent/.hermes/bin/`；PATH 见 §3.4 |

## 3. 常见问题

### 3.1 「无法验证开发者」/ 程序被拦截
浏览器下载的压缩包带 `com.apple.quarantine` 隔离标记。安装脚本开头会对**本安装包目录**执行 `xattr -dr com.apple.quarantine`。双击 `安装Hermes.command` 被拦时：系统设置 → 隐私与安全性 → 底部「仍要打开」；或改用 `bash install-offline.sh`（用 bash 读脚本不受拦截）。

### 3.2 git / 命令行开发者工具
`xcode-select -p` 报错或 `git --version` 提示安装开发者工具：运行 `xcode-select --install`，让用户点「安装」。弹窗说「当前无法安装」：从 https://developer.apple.com/download/all/ 下载 Command Line Tools 的 dmg（要 Apple ID，让用户自己下）。目录残缺：`sudo rm -rf /Library/Developer/CommandLineTools` 后重装——这一步需要用户输入密码，请用户自己执行。有 Homebrew 也可以 `brew install git`。

### 3.3 网络 / 代理 / 镜像
- 镜像变量写在 `~/.zshrc` 的 `# >>> Hermes 国内镜像 >>>` 段；换镜像：`bash install-offline.sh --mirror aliyun`（或 ustc），已写入的段要先手动改掉。
- 用户开了代理（Clash 等）：`scutil --proxy` 能看到系统代理，但终端不一定走；需要时 `export https_proxy=http://127.0.0.1:7890 http_proxy=http://127.0.0.1:7890` 后重跑。代理和国内镜像一起用时，镜像域名最好加进 `NO_PROXY`。
- 日志出现 `Updating ... to the latest stable release` 或去 api.github.com：说明 `config.yaml` 的 update 段没写上（比如用户之前已有 config.yaml），这时官方会联网查版本，网络差会很慢。处理：在 `~/.hermes/config.yaml` 补上 update.installs 段（格式见 install-offline.sh 第 4 节），之后重跑就不会再查。

### 3.4 装好了但输入 hermes 提示找不到
官方会往 `~/.zshrc`、`~/.zprofile`（bash 用户是 `~/.bashrc`、`~/.profile`）加 `~/.local/bin`。要**新开**终端窗口才生效；或当前窗口 `source ~/.zshrc`。

### 3.5 Rosetta
在 Apple 芯片上用「使用 Rosetta 打开」的终端，`uname -m` 会显示 x86_64。安装脚本会自动用 `arch -arm64` 切回原生；用户日常也应关掉终端的 Rosetta 选项（访达 → 应用程序 → 实用工具 → 终端 → 显示简介）。

### 3.6 权限
`~/.hermes` 或其中文件属主是 root（以前用 sudo 装过）：请用户自己执行 `sudo chown -R "$(whoami)" ~/.hermes`，然后重跑。不要用 sudo 跑安装脚本。

## 4. 修复、升级、卸载

- 修复：重跑 `bash install-offline.sh --no-setup`。
- 升级：网络通时 `hermes update`；网络差就下载新版离线包重跑。
- 卸载（先让用户确认，`.env` 里有密钥）：`rm -rf ~/.hermes/hermes-agent ~/.local/bin/hermes`，再删 `~/.zshrc` 里 Hermes 相关的几行。

## 5. 参数

`--mirror tuna|aliyun|ustc|none`、`--online`、`--skip-browser`、`--skip-computer-use`、`--no-persist-mirrors`、`--no-setup`。

## 6. 向老师报告的模板

```
系统：macOS <版本>，芯片 <Apple/Intel>
现象：<哪一步、报什么错码>
已尝试：<做了什么>
附件：logs/diagnose-*.txt、logs/install-*.log
```
