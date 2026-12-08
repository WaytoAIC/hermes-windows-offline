# AGENTS.md —— 给 AI 助手：怎么用这个仓库帮用户装 Hermes Agent

> 读者：Claude Code / Codex / Cursor 等能执行命令的 Agent。用户把这个仓库（或链接）丢给你，通常意思是「帮我在这台电脑上装好 Hermes Agent」。
> 维护本仓库代码的说明在文末 §5。

## 1. 先判断该不该用本仓库

运行 `$PSVersionTable.PSVersion; [Environment]::OSVersion.Version; $env:PROCESSOR_ARCHITECTURE`（或在非 Windows 上 `uname -a`）。

| 情况 | 怎么做 |
|---|---|
| Windows 10 1809+ / 11 / Server 2019+，64 位 | 用本仓库，走 §2 |
| macOS / Linux / WSL | **不用本仓库**。用官方：`curl -fsSL https://hermes-agent.nousresearch.com/install.sh \| bash` 或看 https://github.com/NousResearch/hermes-agent 的 README；国内网络慢可设 `PIP_INDEX_URL=https://pypi.tuna.tsinghua.edu.cn/simple`、`npm_config_registry=https://registry.npmmirror.com/` |
| Win7 / Win8.1 / 32 位 | 装不了，如实告诉用户（Python 3.14、Node 26 不支持），建议换电脑或用 WSL2 |
| 已经装过（`%LOCALAPPDATA%\hermes\hermes-agent\.git` 存在） | 先问用户是要修复还是升级。修复：照常跑 §2（幂等）；升级且网络通：`hermes update` |

## 2. 安装（一条命令）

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

## 3. 失败了怎么办

1. 看 bootstrap 打印的错误码：

| 码 | 含义 | 处理 |
|---|---|---|
| B01-OS / B02-ARCH | 系统不支持 | 见 §1 |
| B20-API | 连不上 api.github.com | 请用户从老师给的网盘下载 zip，用 `-ZipPath` 重跑 |
| B22-DIGEST | 拿不到官方哈希 | 同上；不要关闭校验 |
| B23-DOWNLOAD | 所有下载源都失败 | 同上；或用户有代理时设 `$env:HTTPS_PROXY` 后重跑 |
| B30-UNZIP | 解压失败 | 磁盘空间 / 杀毒；换 `-Dest` 到别的盘 |
| B40-INSTALL | 安装包内安装器失败 | 进入第 2 步 |

2. 安装器本身的问题：读解压目录里的 **`C:\HermesSetup\Hermes-Windows-<arch>-<版本>\AGENTS.md`**（完整排障手册：E 系列错误码、杀毒、代理、长路径、中文用户名、PATH、镜像），并运行同目录的 `diagnose.ps1` 生成诊断报告。
3. 修完重跑 §2 的命令即可，安装是幂等的，已下载、已完成的部分不会重来。

## 4. 红线

- 不关杀毒软件、不改组策略、不以管理员身份重装；需要加白名单时请用户自己点。
- 不删 `%LOCALAPPDATA%\hermes`（里面有用户的 `.env` 密钥和会话）。
- 不从本文件之外的来源下载安装包；镜像下载必须过 SHA256 校验，不许为了「能装上」跳过校验。
- 不把用户的 API Key、`.env` 内容贴到任何地方。

## 5. 维护本仓库（开发者）

- `package/`：进安装包的文件模板，`@@PACK_VERSION@@` 等占位符由 `tools/build.py` 填充；`package/AGENTS.md` 是随包分发的排障手册。
- `tools/build.py`：本地打包 `python3 -I tools/build.py --version latest --out dist`（只用标准库）。
- `.github/workflows/build-test.yml`：Actions → build-and-test。`publish=true` 时：打包 → Windows Server 2022/2025 + Windows 11 ARM 实装测试 → 全过才发 Release `offline-<tag>` → 再用 `bootstrap.ps1` 从 Release 端到端装一遍。
- Hermes 出新版：跑一次 build-and-test（`version=latest`, `publish=true`）即可，不用改代码；只有官方安装器结构变化（stage、store 路径、pin 变量名）才需要改 `install-offline.ps1` / `build.py`。
- 改 `.ps1` 保持 UTF-8 带 BOM（Windows PowerShell 5.1 才能正确读中文），`.gitattributes` 已对这些文件关闭换行转换。
