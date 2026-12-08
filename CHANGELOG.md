# Changelog

## Unreleased

- 修复：包内补带 uv 需要的精简版 Python（install_only_stripped），引导 Python 不再回落联网下载；测试新增「必须全部命中包内文件」断言；同版本重打可覆盖 Release 文件。
- Fix: bundle the stripped Python build uv installs, so the bootstrap interpreter no longer downloads online; CI now asserts every bundled file is used; rebuilding the same version replaces release assets.

- 新增 `bootstrap.ps1` 一键入口与仓库根 `AGENTS.md`：Agent 拿到仓库即可自动判断、下载（国内加速镜像 + GitHub SHA256 校验）、安装；发布后自动用它端到端验证。
- Added `bootstrap.ps1` and root `AGENTS.md` so an agent can install end to end; CI verifies the release through it.

- 首个公开版本：Hermes Agent Windows 离线 / 国内加速安装包（x64 + arm64），给 AI 助手的排障手册 `AGENTS.md`，诊断脚本，GitHub Actions 多版本 Windows 实装测试与自动发布。
- First public version: offline / China-friendly Windows packages (x64 + arm64), `AGENTS.md` troubleshooting runbook for AI agents, diagnostics script, CI that installs on multiple Windows versions before releasing.
