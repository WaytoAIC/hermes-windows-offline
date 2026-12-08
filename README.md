## 🚀 Way to AIC | 通往 AI 电商之路
---
### 🌐 官网 Website
- https://waytoaic.com
- https://www.waytoaic.com
---

### 👥 社群招募 Community
`Way to AIC 社群招募 | WaytoAIC.com`

<p align="center">
  <img src="https://github.com/user-attachments/assets/d9f8bbf4-2056-4780-975d-86c885b52bab" width="70%">
</p>

---

### 📣 公众号 WeChat Official Account
`维正 WaytoAIC`

<p align="center">
  <img src="https://github.com/user-attachments/assets/71c71a5c-e68a-4f30-9afb-f2b056619991" width="300">
</p>

---

### 🧠 知识星球 Xiaozhixing
`AI电商之路 WaytoAIC`

<p align="center">
  <img src="https://github.com/user-attachments/assets/9eccef07-0e84-45a7-a415-affcb18c928d" width="200">
  <img src="https://github.com/user-attachments/assets/4e99fbc3-1981-4fee-b113-c9821141102d" width="400">
</p>

---

### 🧩 About Way to AIC

**AIC = AI Commerce**

在 AI 重塑商业的时代，我们希望和每一个拥抱 AI 的卖家：

- 找到场景
- 定义问题
- 积累能力
- 设计系统

共同通往 AI 电商之路。

> Way to AIC 不是教学，不是工具，
> 而是一条所有电商人共同走的进化之路。

### WaytoAIC 理念 | Principles

| 中文 | English |
|---|---|
| 场景先于方法 | Context before method |
| AI 的价值来自真实业务场景，而不是技术本身。 | AI creates value through real business contexts, not through technology alone. |
| 问题先于答案 | Problem before answer |
| 定义问题，比拥有工具更重要。 | Defining the problem matters more than collecting tools. |
| 系统胜过技巧 | System over tricks |
| 技巧是术，系统才是道，决定卖家的上限。 | Tricks are tactical; systems define long-term leverage and ceiling. |
| 共创优于独行 | Co-creation over solo progress |
| 我们相信，真正的进化发生在共同探索的过程中。 | Real evolution happens through shared exploration. |

---

# hermes-windows-offline

**Hermes Agent 离线 / 国内加速安装包（Windows + macOS）** · Offline & China-friendly installers for [Hermes Agent](https://github.com/NousResearch/hermes-agent) on Windows and macOS

> 非官方项目，与 Nous Research 无隶属关系。Unofficial; not affiliated with Nous Research.
> 仓库名沿用最初的 Windows 版，现已同时提供 macOS 包。The repo name predates macOS support.

## 📦 下载安装 | Quick install

到 [Releases](../../releases) 下载对应安装包：

| 电脑 | 下载 | 安装 |
|---|---|---|
| Windows，Intel/AMD | `Hermes-Windows-x64-*.zip` | 解压到 `C:\HermesSetup`，双击 `Install-Hermes.bat` |
| Windows，骁龙 ARM | `Hermes-Windows-arm64-*.zip` | 同上 |
| Mac，Apple 芯片（M1–M5） | `Hermes-macOS-arm64-*.tar.gz` | 双击解压；打开「终端」，输入 `bash ` 再把 `install-offline.sh` 拖进去，回车 |
| Mac，Intel 芯片 | `Hermes-macOS-x64-*.tar.gz` | 同上 |

装完在**新的**终端窗口输入 `hermes`。

**🤖 交给 AI 助手装**：把本仓库链接丢给 Claude Code / Codex 等 Agent，说「帮我装 Hermes」。它会读 [AGENTS.md](AGENTS.md)：Windows 运行 `bootstrap.ps1`，Mac 运行 `bootstrap.sh`，自动判断架构、下载（GitHub 慢自动换国内加速镜像并按 SHA256 校验）、安装。
**Give it to an AI agent**: point Claude Code / Codex at this repo and ask it to install Hermes — it follows [AGENTS.md](AGENTS.md) and runs `bootstrap.ps1` (Windows) or `bootstrap.sh` (macOS).

装不上：Windows 双击 `Diagnose-Hermes.bat`，Mac 运行 `bash diagnose.sh`，生成诊断报告；或让 AI 助手读包里的 `AGENTS.md` 自动排查。

---

## 中文

### 解决什么问题

官方安装命令（Windows `irm https://hermesagent.com/install.ps1 | iex`，Mac `curl -fsSL https://hermes-agent.nousresearch.com/install.sh | bash`）在国内会从 GitHub 拉 uv、Python、Node、Chromium 等几百 MB 依赖，还要克隆约 450MB 源码，经常卡住或超时。

### 怎么做的

- 官方包管理器下载前会先查 `<HERMES_HOME>/tools/fetch-<sha256>/`，命中就不下载。本包把官方 `pm/lock.json` 锁定的依赖**按 SHA256 原样预置**进去，不改任何官方文件
- 源码随包附带；Python 包走清华镜像（可选阿里 / 中科大 / 直连），npm 走 npmmirror；引导 Python 依次尝试：包内 → npmmirror → 官方
- 锁定 stable 通道，安装时不必联网查版本
- 最后调用**未修改的官方安装器**（`install.ps1` / `install.sh`）完成安装，以后 `hermes update` 照常可用
- Mac 上 git 用系统的「命令行开发者工具」（官方也是这样）；没装时会弹出 Apple 的安装窗口，脚本自动等待

### 支持范围

- Windows 10 1809+ / Windows 11 / Windows Server 2019+；x64 与 ARM64；家庭版、专业版、企业版、LTSC 均可，未激活亦可；不需要管理员权限
- macOS 12+（建议 13.5+）；Apple 芯片与 Intel；不需要 sudo

### 自动更新与测试

- **每天自动检查**官方是否发了新版本（北京时间 9:17）；有新版就自动打包，并在 Windows Server 2022、2025、Windows 11 ARM，以及 macOS 14、15（Apple 芯片）、macOS 15 Intel 上按学员步骤真实安装、冒烟测试、重复安装验证幂等，全部通过才发布 Release，再用一键入口从 Release 端到端装一遍
- 任何一步失败都不会发布，GitHub 会给仓库管理员发失败邮件

**测不到的**：国内网速、360/火绒等杀毒拦截、中文用户名、企业管控的 Mac——这些需要真机验证，欢迎提 Issue 反馈。

### 自己打包

```bash
python3 -I tools/build.py --version latest --out dist            # 四个包
python3 -I tools/build.py --version latest --platforms macos      # 只打 Mac
```

或在 Actions 里运行 **build-and-test**（`version` 填 `latest` 或具体 tag，勾选 `publish` 则测试通过后发布 Release）。

---

## English

### What it is

The official one-liners pull uv, Python, Node, Chromium and more from GitHub and clone a ~450MB repo — slow or failing on networks in mainland China. This project pre-seeds every artifact pinned in Hermes' own `pm/lock.json` (byte-identical, SHA256-verified) into the package manager's fetch cache, ships the source checkout, routes PyPI/npm through China mirrors, and then runs the **unmodified official installer** (`install.ps1` / `install.sh`). `hermes update` keeps working afterwards. On macOS, git comes from Apple's Command Line Tools, as with the official installer.

### Supported

Windows 10 1809+, Windows 11, Windows Server 2019+ (x64, ARM64, no admin rights); macOS 12+ (Apple silicon and Intel, no sudo).

### Updates and CI

A scheduled workflow checks for a new Hermes release every day. When there is one, GitHub Actions builds all four packages and installs them for real on Windows Server 2022/2025, Windows 11 ARM, macOS 14/15 (Apple silicon) and macOS 15 Intel, then publishes the release and installs it once more through the bootstrap scripts. Not covered: mainland network speed, third-party antivirus, non-ASCII user names.

---

## 📁 结构 | Layout

| Path | Purpose |
|---|---|
| `bootstrap.ps1` / `bootstrap.sh` | 一键入口（Windows / Mac）：选架构 → 下载并校验 → 安装 / one-command entry |
| `AGENTS.md` | 给 AI 助手的安装决策与红线 / how an agent should install |
| `package/` | Windows 安装包文件模板 / Windows package templates |
| `package-mac/` | macOS 安装包文件模板 / macOS package templates |
| `package*/AGENTS.md` | 给 AI 助手的排障手册 / troubleshooting runbooks for AI agents |
| `tools/build.py` | 打包脚本 / build script (stdlib only) |
| `.github/workflows/build-test.yml` | 打包 + Windows/macOS 实装测试 + 发布 / build, test, release |
| `.github/workflows/auto-release.yml` | 每天检查新版本，有则自动跑上面的流程 / daily new-release check |

## ⚖️ 许可 | License

本仓库代码 MIT（见 [LICENSE](LICENSE)）。Release 中再分发的第三方组件保持各自原许可，见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)。
Code in this repo is MIT. Third-party components redistributed in release packages keep their own licenses — see [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
