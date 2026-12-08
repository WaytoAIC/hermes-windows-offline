# hermes-windows-offline

把 Hermes Agent 官方 Windows 安装（`irm https://hermesagent.com/install.ps1 | iex`）做成给国内学员用的离线 / 加速安装包，并在 GitHub Actions 的真 Windows 上自动验证。

## 一次发版怎么做

GitHub → Actions → **build-and-test** → Run workflow：

- `version`：`latest` 或某个 tag（如 `v0.23.6`）
- `publish`：勾上 = 全部测试通过后发 Release（`offline-<tag>`），学员从 Release 下载

流程：`build`（Ubuntu 打 x64 / arm64 两个包）→ `test`（Windows Server 2022、2025 x64 + Windows 11 ARM 上按学员步骤真装、冒烟、重跑幂等、出诊断）→ `release`。

本地打包：`python3 -I tools/build.py --version latest --out dist`

## 目录

| 路径 | 说明 |
|---|---|
| `package/` | 进安装包的文件模板（`@@PACK_VERSION@@` 等占位符由 build.py 填） |
| `package/AGENTS.md` | 给学员的 AI 助手看的排障手册 |
| `tools/build.py` | 打包：拉源码 → 下官方 install.ps1 → 按 `pm/lock.json` 下 Windows 依赖并校验 SHA256 → 出 zip |
| `.github/workflows/build-test.yml` | 打包 + 多版本 Windows 实装测试 + 发布 |

## 原理（一句话）

官方包管理器下载前先查 `%LOCALAPPDATA%\hermes\tools\fetch-<sha256>\`，命中就不下载；本包把 GitHub 上的依赖预置进去，Python 包走清华镜像、npm 走 npmmirror，并锁定 stable 通道避免安装时联网查版本。

## 测试覆盖不到的

CI 机器在海外、无 360/火绒、非中文用户名、预装了开发工具——国内网速、杀软拦截、中文路径需真机或国内云电脑验收。
