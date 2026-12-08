# AGENTS.md —— 给 AI 助手：怎么用这个仓库帮用户装 Hermes Agent（Windows / macOS）

> 读者：Claude Code / Codex / Cursor 等能执行命令的 Agent。用户把这个仓库（或链接）丢给你，通常意思是「帮我在这台电脑上装好 Hermes Agent」。
> 维护本仓库代码的说明在文末 §5。

## 1. 先判断该不该用本仓库

运行 `$PSVersionTable.PSVersion; [Environment]::OSVersion.Version; $env:PROCESSOR_ARCHITECTURE`（或在非 Windows 上 `uname -a`）。

| 情况 | 怎么做 |
|---|---|
| Windows 10 1809+ / 11 / Server 2019+，64 位 | 用本仓库，走 §2 |
| macOS 12+（Apple 芯片或 Intel） | 用本仓库，走 §2B |
| Linux / WSL | **不用本仓库**。用官方：`curl -fsSL https://hermes-agent.nousresearch.com/install.sh \| bash` 或看 https://github.com/NousResearch/hermes-agent 的 README；国内网络慢可设 `PIP_INDEX_URL=https://pypi.tuna.tsinghua.edu.cn/simple`、`npm_config_registry=https://registry.npmmirror.com/` |
| Win7 / Win8.1 / 32 位 / macOS 11 及更早 | 装不了，如实告诉用户（Python 3.14、Node 26 不支持），建议升级系统或换电脑 |
| 已经装过（Windows `%LOCALAPPDATA%\hermes\hermes-agent\.git`，Mac `~/.hermes/hermes-agent/.git` 存在） | 先问用户是要修复还是升级。修复：照常跑 §2（幂等）；升级且网络通：`hermes update` |

## 2. 安装（一条命令）

### 2A. Windows

在本仓库目录里（用户只给了链接就先下载 `bootstrap.ps1` 这一个文件）：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\bootstrap.ps1 -NoSetup
```

它会自动：判断架构（x64 / arm64）→ 查最新 Release → 下载对应安装包（GitHub 直连 5 分钟没下完就换国内加速镜像，断点续传）→ **用 GitHub API 给出的 SHA256 校验**（镜像被篡改会被拒）→ 解压到 `C:\HermesSetup` → 运行包内 `install-offline.ps1`（预置依赖、国内镜像、最后调用未修改的官方安装器）。

- 一定加 `-NoSetup`：配置向导是交互式的，Agent 跑会卡住。装完让**用户自己**在新终端运行 `hermes setup` 填 API Key；不要索要或代填用户的密钥。
- 耗时 10–30 分钟，命令要放后台或给足超时（≥ 45 分钟），不要中途杀掉重来。
- 用户已经从网盘等渠道下好压缩包：`-ZipPath <zip路径>`（有 SHA256 就加 `-Sha256 <hex>`）。
- 常用开关：`-Mirror aliyun|ustc|none`、`-SkipBrowser`、`-SkipComputerUse`、`-Dest D:\HermesSetup`。

成功的判据：最后一行是 `全部完成`，且新开的 PowerShell 里 `hermes --version` 能输出版本号。

### 2B. macOS

在本仓库目录里（用户只给了链接就先下载 `bootstrap.sh` 这一个文件）：

```bash
bash bootstrap.sh --no-setup
```

流程与 Windows 相同：按芯片选 `Hermes-macOS-arm64` / `x64` 包 → 下载（直连 5 分钟没完就换国内加速镜像，断点续传）→ GitHub SHA256 校验 → 解压到 `~/HermesSetup` → 运行包内 `install-offline.sh`。

- 一定加 `--no-setup`，理由同上；耗时同上，超时给足 45 分钟。
- 这台 Mac 没有 git 时，脚本会弹出 Apple「命令行开发者工具」安装窗口：**请用户在弹窗里点「安装」**，脚本自动等它装完（Agent 运行时没有终端输入，脚本会直接报 E11-GIT 退出——让用户装完开发者工具后再重跑）。
- 用户已下好压缩包：`--file <路径> [--sha256 <hex>]`。常用开关：`--mirror aliyun|ustc|none`、`--skip-browser`、`--skip-computer-use`、`--dest <目录>`。
- 不要用 sudo 跑。

成功的判据：最后一行是 `全部完成`，且新开的终端里 `hermes --version` 能输出版本号（或直接 `~/.local/bin/hermes --version`）。

## 3. 失败了怎么办

1. 看 bootstrap 打印的错误码：

| 码 | 含义 | 处理 |
|---|---|---|
| B01-OS / B02-ARCH | 系统不支持 / 包与芯片不匹配 | 见 §1 |
| B20-API | 连不上 api.github.com | 请用户从老师给的网盘下载安装包，Windows 用 `-ZipPath`、Mac 用 `--file` 重跑 |
| B22-DIGEST | 拿不到官方哈希 | 同上；不要关闭校验 |
| B23-DOWNLOAD | 所有下载源都失败 | 同上；或用户有代理时设 `$env:HTTPS_PROXY` 后重跑 |
| B30-UNZIP | 解压失败 | 磁盘空间 / 杀毒；换 `-Dest` 到别的盘 |
| B40-INSTALL | 安装包内安装器失败 | 进入第 2 步 |

2. 安装器本身的问题：读解压目录里的 **AGENTS.md**（完整排障手册，E 系列错误码），并运行同目录的诊断脚本生成报告：
   - Windows：`C:\HermesSetup\Hermes-Windows-<arch>-<版本>\AGENTS.md`，`diagnose.ps1`（杀毒、代理、长路径、中文用户名、PATH、镜像）
   - Mac：`~/HermesSetup/Hermes-macOS-<arch>-<版本>/AGENTS.md`，`bash diagnose.sh`（隔离标记、开发者工具、代理、Rosetta、PATH、权限）
3. 修完重跑 §2 的命令即可，安装是幂等的，已下载、已完成的部分不会重来。

## 4. 红线

- 不关杀毒软件、不改组策略、不以管理员身份重装；Mac 上不关 Gatekeeper / SIP、不用 sudo 装；需要加白名单或输密码时请用户自己操作。
- 不删 `%LOCALAPPDATA%\hermes` 或 `~/.hermes`（里面有用户的 `.env` 密钥和会话）。
- 不从本文件之外的来源下载安装包；镜像下载必须过 SHA256 校验，不许为了「能装上」跳过校验。
- 不把用户的 API Key、`.env` 内容贴到任何地方。

## 5. 维护本仓库（开发者）

- `package/`（Windows）、`package-mac/`（macOS）：进安装包的文件模板，`@@PACK_VERSION@@` 等占位符由 `tools/build.py` 填充；各自的 `AGENTS.md` 是随包分发的排障手册。
- `tools/build.py`：本地打包 `python3 -I tools/build.py --version latest --out dist [--platforms windows,macos]`（只用标准库）。
- `.github/workflows/build-test.yml`：Actions → build-and-test。`publish=true` 时：打包 → Windows Server 2022/2025 + Windows 11 ARM + macOS 15/26 + macOS 15 Intel 实装测试 → 全过才发 Release `offline-<tag>` → 再用 `bootstrap.ps1` / `bootstrap.sh` 从 Release 端到端装一遍。
- `.github/workflows/auto-release.yml`：每天 01:17 UTC 查官方最新稳定版，本仓库还没有 `offline-<tag>` 就调用 build-and-test 发布。Hermes 出新版不用人管；只有官方安装器结构变化（stage、store 路径、pin 变量名）才需要改 `install-offline.*` / `build.py`，那时自动发布会因测试失败而停住并发邮件。
- 注意：公开仓库 60 天没有提交，GitHub 会自动停用定时任务（会提前发邮件），到 Actions 页面点一下重新启用即可。
- 改 `.ps1` 保持 UTF-8 带 BOM（Windows PowerShell 5.1 才能正确读中文），`.gitattributes` 已对这些文件关闭换行转换；`.sh` / `.command` 保持 LF，且 macOS 自带 bash 3.2，不要用关联数组、`${var,,}`、`mapfile` 等新语法。
