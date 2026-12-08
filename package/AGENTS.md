# AGENTS.md —— Hermes Agent Windows 离线安装包排障手册（给 AI 助手读）

> 读者：帮学员排查安装问题的 AI 助手（Claude Code / Codex / Cursor / 任何能跑 PowerShell 的 Agent）。
> 学员多是跨境电商新人，不懂命令行。你的目标：**定位原因 → 用最少的步骤修好 → 用大白话告诉学员发生了什么**。

## 0. 行为规则（先读）

1. **先诊断再动手**：第一步永远是运行 `Diagnose-Hermes.bat`（或 `powershell -NoProfile -ExecutionPolicy Bypass -File .\diagnose.ps1`），读 `logs\diagnose-*.txt` 和最新的 `logs\install-*.log`。
2. **一次只改一个变量**，改完重跑 `Install-Hermes.bat`。安装器是幂等的：重跑会跳过已完成的步骤，不会重复下载。
3. **不要做的事**：
   - 不要关闭杀毒软件 / Defender 实时防护 / 防火墙；只允许给 `%LOCALAPPDATA%\hermes` 加白名单，并且先征得学员同意。
   - 不要改系统执行策略的 MachinePolicy / 组策略；不要以管理员身份重装（本安装是纯用户级，不需要管理员）。
   - 不要删除 `%LOCALAPPDATA%\hermes` 整个目录（里面有学员的 `.env` API Key、会话记录）。要重装源码只挪走 `hermes-agent` 子目录。
   - 不要把学员的 API Key、`.env` 内容贴到任何网站或日志里。
   - 不要从来路不明的网站下载替代文件；只用本包、官方 GitHub、下文列出的国内镜像。
4. 修好后让学员**打开一个新的终端窗口**再输入 `hermes`（PATH 只对新窗口生效）。

## 1. 这个包是怎么工作的（排障需要的心智模型）

官方安装命令 `irm https://hermesagent.com/install.ps1 | iex` 的流程，以及本包在每一步做的加速：

| 阶段 | 官方行为 | 慢 / 失败的原因 | 本包的处理 |
|---|---|---|---|
| prerequisites | 从 GitHub 下 PortableGit (~60MB) | GitHub 慢/被墙 | 包内自带，预解压到 `tools\git-@@GIT_VERSION@@-win32-<arch>` |
| repository | `git clone` GitHub 仓库 (~450MB) + 查最新 release | GitHub 慢/被墙；查版本会卡几十秒~几分钟 | 包内自带 @@PACK_VERSION@@ 源码（`seed\hermes-agent-git.zip`），并在 `config.yaml` 写入 `update.installs.<id>.channel: stable`，官方安装器就直接沿用现有检出 |
| venv | 下载 uv（GitHub）+ `uv python install`（GitHub） | 同上 | uv 预解压到 `tools\uv-@@UV_VERSION@@-win32-<arch>`；Python 先用包内文件，失败换 npmmirror，再失败才回官方 |
| python-deps | `pm install`：下载 Python/Node/pnpm/ripgrep/Chromium/cua-driver/ffmpeg/gh（大多在 GitHub），然后 `uv sync` 装 PyPI 包 | GitHub + PyPI 慢 | 所有二进制按 SHA256 预置进 PM 缓存 `tools\fetch-<sha256>\<文件名>`，PM 命中缓存不再下载；PyPI 走 `PIP_INDEX_URL`（默认清华） |
| products | 构建 TUI/Web 前端，pnpm 装 npm 包 | npm 官方源慢 | `npm_config_registry=https://registry.npmmirror.com/` |
| config / setup / gateway | 生成配置、交互式填 API Key、可选后台服务 | — | 本包用 `-NonInteractive` 跑官方安装器，最后单独运行 `hermes setup` |

关键路径（默认，未设 `HERMES_HOME` 时）：

- 主目录 `HermesHome` = `%LOCALAPPDATA%\hermes`
- 源码 `InstallDir` = `%LOCALAPPDATA%\hermes\hermes-agent`
- 工具/依赖缓存 `Store` = `%LOCALAPPDATA%\hermes\tools`
- 命令 = `%LOCALAPPDATA%\hermes\bin\hermes.exe` 或 `hermes.cmd`（安装时加入用户 PATH）
- 配置 = `%LOCALAPPDATA%\hermes\config.yaml`，密钥 = `%LOCALAPPDATA%\hermes\.env`
- 本包日志 = `<安装包目录>\logs\install-*.log`；官方安装器输出也会写进同一个日志
- 官方安装器内置的二进制备用源：`https://hermes-assets.nousresearch.com/upstream/sha256/<sha256>`（同哈希的官方镜像，GitHub 不通时自动用）

官方安装器失败时会打印 `[X] <原因>`，并带失败类别（如 `download_failed`、`git_clone_failed`、`deps_install_failed`）。**日志里最后一个 `[X]` 行就是根因**。

本包自己的错误码：

| 码 | 含义 | 处理 |
|---|---|---|
| E01-OS | Windows 版本过低 | 见 §3.1 |
| E02-ARCH | 32 位系统 / 未知架构 | 无解，需 64 位 Windows |
| E03-DISK | 剩余空间 < 6GB | 清理磁盘，或设 `HERMES_HOME` 到别的盘（§3.9） |
| E04-PACK / E05-SEED | 包没解压完整 / 文件损坏 | 重新完整解压；仍坏则重新下载安装包 |
| E10-UV / E11-GIT | 预置的 uv / git 无法运行或解压 | 多半是杀毒拦截（§3.4），其次路径过长（§3.6） |
| E12-PY | 引导 Python 三个来源都装不上 | §3.5 |
| E20-DIR | 安装目录已存在但不是 Hermes | 把 `%LOCALAPPDATA%\hermes\hermes-agent` 改名挪走后重跑 |
| E21-SRC | 源码释放/检出失败 | 删掉刚生成的 `hermes-agent` 目录重跑；检查杀毒/路径 |
| E30-OFFICIAL | 官方安装器某阶段失败 | 看日志最后一个 `[X]`，按 §2 表格分流 |
| E40-VERIFY | 装完找不到 hermes 命令 | §3.8 |

## 2. 按症状分流

| 日志 / 现象 | 最可能原因 | 去哪节 |
|---|---|---|
| 双击 bat 闪退 / “无法加载文件…因为在此系统上禁止运行脚本” | 执行策略被组策略锁死 | §3.2 |
| 中文全是乱码 | 控制台代码页；不影响安装 | §3.3 |
| `uv.exe 无法运行`、文件“被删除/隔离”、`Access is denied`、`拒绝访问` | 杀毒软件（360/火绒/腾讯/Defender） | §3.4 |
| `download_failed`、`timed out`、`SSL`、`certificate`、`TrustFailure` | 网络 / 代理 / 证书 | §3.5 |
| `uv timed out`、`Failed to download`（PyPI 包） | PyPI 镜像慢或不通 | §3.5.2 |
| `ERR_PNPM`、`npm ERR!`、`ETIMEDOUT registry` | npm 源 | §3.5.3 |
| `Filename too long`、`path too long`、`MAX_PATH` | 路径过长 | §3.6 |
| 用户名是中文/带空格，报 `does not exist` | 8.3 短路径问题 | §3.7 |
| 安装成功但输入 `hermes` 提示“无法识别” | PATH 未刷新 | §3.8 |
| `cua-driver` / `chromium` 相关失败 | 可选组件 | 加 `-SkipComputerUse` / `-SkipBrowser` 重跑 |
| `could not look up the latest stable release` 只是警告 | 正常：查不到最新版就沿用包内版本 | 无需处理 |
| `deps_install_failed` 且提示编译 / `Microsoft Visual C++` / `link.exe` | 某个包没有 Windows 预编译 wheel，需要编译器 | §3.10 |
| 公司电脑 / 学校电脑，各种拒绝 | 组策略、代理、AppLocker | §3.2 + §3.5.1；可能需要 IT 放行 |

## 3. 处理手册

### 3.1 Windows 版本与授权

- 支持：Windows 10 1809+（Build ≥ 17763）、Windows 11、Windows Server 2019/2022/2025；x64 与 ARM64（骁龙本）。
- 家庭版 / 专业版 / 企业版 / 教育版 / LTSC / N 版都可以；**不需要管理员权限**，全部装在当前用户目录。
- **Windows 未激活不影响安装**。
- Win7 / Win8.1 / 32 位：Python 3.14 与 Node 26 已不支持，无法安装。建议学员用 WSL2 或换电脑。
- 查版本：`winver` 或 `(Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion').CurrentBuildNumber`。
- 软件许可：Hermes Agent 是 MIT 协议；包内的 Git for Windows（GPLv2）、FFmpeg（GPL 版）、Chromium（BSD）、Python（PSF）、Node（MIT）均为原样再分发，未修改。

### 3.2 脚本被禁止运行

`Install-Hermes.bat` 已经用 `-ExecutionPolicy Bypass`。如果仍被拦：

```powershell
Get-ExecutionPolicy -List
```

- 若 `MachinePolicy` / `UserPolicy` 是 `AllSigned` / `Restricted`：是公司/学校组策略，Bypass 无效。**不要尝试绕过**，告诉学员找 IT，或换自己的电脑。
- 若只是文件带“来自网络”标记：`Get-ChildItem -Recurse <安装包目录> | Unblock-File` 后重跑。
- 若 bat 闪退看不到信息：在资源管理器地址栏输入 `cmd` 回车，再运行 `Install-Hermes.bat`，窗口不会关。

### 3.3 中文乱码

不影响安装结果。想看清楚：`chcp 65001` 后重跑，或直接打开 `logs\install-*.log`（UTF-8）。

### 3.4 杀毒软件拦截

症状：`uv.exe`、`git.exe`、`cua-driver.exe`、`ffmpeg.exe` 被删/隔离；`Access is denied`；解压退出码非 0。

1. 让学员打开杀毒软件的“隔离区/恢复区”，恢复被隔离的文件并“添加信任”。
2. 把 `%LOCALAPPDATA%\hermes` 加入信任目录（征得学员同意后，由学员自己点）。
   - Windows Defender（需管理员）：`Add-MpPreference -ExclusionPath "$env:LOCALAPPDATA\hermes"`
3. 删掉被破坏的那一个工具目录（如 `tools\uv-@@UV_VERSION@@-win32-x64`）后重跑；缓存里的 `fetch-*` 还在，不会重新下载。
4. 实在不行：加 `-SkipComputerUse`（cua-driver 最常被误报）。

### 3.5 网络问题

先看诊断报告 `CONNECTIVITY` 段，哪些 FAIL。

#### 3.5.1 代理 / 梯子

- 学员开了 Clash 等代理且“系统代理”打开：大部分情况能加速 GitHub。若报 SSL/证书错误，多半是代理的 MITM 或规则问题：先关掉系统代理重跑（本包设计为不翻墙也能装）。
- 只有命令行需要代理时：
  ```powershell
  $env:HTTPS_PROXY='http://127.0.0.1:7890'; $env:HTTP_PROXY=$env:HTTPS_PROXY
  .\Install-Hermes.bat
  ```
- 公司代理带自签证书：`$env:UV_NATIVE_TLS='1'` 让 uv 使用 Windows 证书库。

#### 3.5.2 Python 包（PyPI）

默认 `PIP_INDEX_URL=https://pypi.tuna.tsinghua.edu.cn/simple`。换镜像重跑：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\install-offline.ps1 -Mirror aliyun   # 或 ustc / none
```

注意：脚本**不会覆盖**学员已有的用户级环境变量。若之前写入过别的值，先删掉：
`[Environment]::SetEnvironmentVariable('PIP_INDEX_URL', $null, 'User')`，再开新窗口重跑。
慢网：`$env:UV_CONCURRENT_DOWNLOADS='1'; $env:UV_HTTP_TIMEOUT='600'`。

说明：Hermes 的包管理器自身运行时（PM runtime）为保证锁文件一致，会**忽略镜像、直连 PyPI**（files.pythonhosted.org，国内一般可直连，只是慢）。看到它走 pypi.org 是正常的。

#### 3.5.3 npm / pnpm

默认 `npm_config_registry=https://registry.npmmirror.com/`。npmmirror 偶尔同步延迟，报某个版本 404 时可以临时切回官方：`$env:npm_config_registry='https://registry.npmjs.org/'` 后重跑。

#### 3.5.4 二进制下载（GitHub）

本包已预置当前锁定版本的全部 Windows 二进制。若日志里仍出现从 github.com 下载某个文件，说明：
- 源码版本被升级了（用了 `-Online` 或学员跑过 `hermes update`），锁文件里的版本与包内不一致 —— 正常走官方的 `hermes-assets.nousresearch.com` 备用源；
- 或者是 llama.cpp / whisper.cpp 等**可选**组件，本包未预置。

#### 3.5.5 引导 Python（E12-PY）

脚本依次尝试：包内文件 → `https://registry.npmmirror.com/-/binary/python-build-standalone` → 官方 GitHub。
手动重试某一来源：
```powershell
$uv = "$env:LOCALAPPDATA\hermes\tools\uv-@@UV_VERSION@@-win32-x64\uv.exe"   # ARM 机器把 x64 换成 arm64
$env:UV_PYTHON_INSTALL_MIRROR = 'https://registry.npmmirror.com/-/binary/python-build-standalone'
& $uv python install --no-bin --no-registry cpython-3.14-windows-x86_64-none   # ARM: aarch64
```
若报“找不到该版本”：uv 想要的 Python 小版本与包内文件不同，用 npmmirror 来源即可。

### 3.6 路径过长

- 把安装包解压到短路径，如 `C:\HermesSetup`，不要放在“桌面\某某课程\第3周\资料\...”深层目录。
- 本包已对源码设置 `core.longpaths true`。如仍报错且学员有管理员权限，可开启系统长路径（需学员同意）：
  `New-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\FileSystem' -Name LongPathsEnabled -Value 1 -PropertyType DWORD -Force`

### 3.7 中文用户名 / 带空格的用户名

官方安装器已内置 8.3 短路径修正。仍失败时，最稳的绕法是换一个纯英文路径做主目录：

```powershell
[Environment]::SetEnvironmentVariable('HERMES_HOME', 'D:\hermes', 'User')
$env:HERMES_HOME = 'D:\hermes'
.\Install-Hermes.bat
```

### 3.8 装好了但 `hermes` 命令找不到

1. **关掉所有终端窗口，重新打开一个**再试（PATH 只对新窗口生效）。
2. 仍不行：检查 `%LOCALAPPDATA%\hermes\bin` 下有没有 `hermes.exe`/`hermes.cmd`，并检查用户 PATH：
   `[Environment]::GetEnvironmentVariable('Path','User')`
3. 临时直接用全路径：`& "$env:LOCALAPPDATA\hermes\bin\hermes.exe" --version`
4. 重跑一次 `Install-Hermes.bat` 会重新发布命令并修 PATH。

### 3.9 换安装盘 / C 盘空间不够

设置 `HERMES_HOME`（见 §3.7 的命令，换成 `D:\hermes`），然后重跑。注意已装在 C 盘的旧目录不会自动迁移。

### 3.10 需要编译器（少见）

若某个 Python 包在 Windows 上没有预编译 wheel，uv 会尝试编译并报缺少 MSVC。先确认是不是镜像同步不全导致找不到 wheel：换 `-Mirror none`（直连 PyPI）重跑。仍失败再考虑安装“Visual Studio Build Tools（C++ 生成工具）”，这需要学员同意且下载约 2GB。

## 4. 修复与重装

- **重跑** `Install-Hermes.bat`：幂等，第一选择。
- **修复现有安装**：`hermes doctor`（只诊断）→ `hermes doctor --fix`（征得同意后）。
- **只重装源码**：把 `%LOCALAPPDATA%\hermes\hermes-agent` 改名为 `hermes-agent.bak`，重跑安装包。配置、密钥、会话都在上一层目录，不受影响。
- **升级到新版本**：网络通时 `hermes update`；网络不通时等老师发新版安装包。
- **完全卸载**（会删除 API Key 与会话记录，必须学员明确同意）：删除 `%LOCALAPPDATA%\hermes`，并从用户 PATH 去掉 `...\hermes\bin`；本包写入的用户环境变量 `PIP_INDEX_URL`、`npm_config_registry`、`UV_HTTP_TIMEOUT`、`UV_HTTP_RETRIES`、`UV_CONCURRENT_DOWNLOADS` 可保留或删除。

## 5. 安装器参数速查

```
install-offline.ps1
  -Mirror tuna|aliyun|ustc|none   Python 包镜像（默认 tuna）
  -Online                         不锁版本，安装时查 GitHub 最新稳定版（网络好才用）
  -SkipBrowser                    跳过 Chromium
  -SkipComputerUse                跳过 cua-driver
  -NoPersistMirrors               镜像只对本次生效
  -NoSetup                        装完不进 hermes setup
```

官方安装器（`official\install.ps1`，未修改的官方原版，@@BUILD_DATE@@ 下载）另有：`-ShowResolvedPaths`（打印解析到的路径，排查路径问题首选）、`-Verbose`、`-Channel stable|main`、`-InstallGatewayService`。

## 6. 向学员汇报的模板

> 问题：<一句话，大白话>
> 原因：<一句话>
> 我做了：<步骤，1-3 条>
> 现在：<已修好 / 需要你做的一件事>

## 7. 本包信息

- Hermes Agent 版本：@@PACK_VERSION@@（commit @@PACK_COMMIT_SHORT@@，发布于 @@RELEASE_DATE@@），源仓库 https://github.com/NousResearch/hermes-agent
- 官方安装脚本：https://hermesagent.com/install.ps1（@@BUILD_DATE@@ 抓取，原样放在 `official\`）
- 包内二进制清单与 SHA256：`seed\seed-manifest.json`
