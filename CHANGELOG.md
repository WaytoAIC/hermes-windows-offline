# Changelog

## Unreleased

- 新增 macOS 安装包（Apple 芯片 arm64 + Intel x64）、`bootstrap.sh` 一键入口、Mac 版排障手册与诊断脚本；CI 增加 macOS 15/26 与 macOS 15 Intel 实装测试。
- 一键入口在 GitHub API 不可用或被限流时，改从 github.com 获取版本与校验值（教室共用 IP 常见）。
- 新增每日自动检查：官方发新版后自动打包、全平台实装测试、通过即发布。
- Added macOS packages (arm64 + x64), `bootstrap.sh`, macOS runbook and diagnostics; CI installs on macOS 15/26 and macOS 15 Intel. A daily workflow now builds, tests and publishes new Hermes releases automatically.

- 修复：包内补带 uv 需要的精简版 Python（install_only_stripped），引导 Python 不再回落联网下载；测试新增「必须全部命中包内文件」断言；同版本重打可覆盖 Release 文件。
- Fix: bundle the stripped Python build uv installs, so the bootstrap interpreter no longer downloads online; CI now asserts every bundled file is used; rebuilding the same version replaces release assets.

- 新增 `bootstrap.ps1` 一键入口与仓库根 `AGENTS.md`：Agent 拿到仓库即可自动判断、下载（国内加速镜像 + GitHub SHA256 校验）、安装；发布后自动用它端到端验证。
- Added `bootstrap.ps1` and root `AGENTS.md` so an agent can install end to end; CI verifies the release through it.

- 首个公开版本：Hermes Agent Windows 离线 / 国内加速安装包（x64 + arm64），给 AI 助手的排障手册 `AGENTS.md`，诊断脚本，GitHub Actions 多版本 Windows 实装测试与自动发布。
- First public version: offline / China-friendly Windows packages (x64 + arm64), `AGENTS.md` troubleshooting runbook for AI agents, diagnostics script, CI that installs on multiple Windows versions before releasing.
