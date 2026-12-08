# Changelog

## Unreleased

- 新增 `bootstrap.ps1` 一键入口与仓库根 `AGENTS.md`：Agent 拿到仓库即可自动判断、下载（国内加速镜像 + GitHub SHA256 校验）、安装；发布后自动用它端到端验证。
- Added `bootstrap.ps1` and root `AGENTS.md` so an agent can install end to end; CI verifies the release through it.

- 首个公开版本：Hermes Agent Windows 离线 / 国内加速安装包（x64 + arm64），给 AI 助手的排障手册 `AGENTS.md`，诊断脚本，GitHub Actions 多版本 Windows 实装测试与自动发布。
- First public version: offline / China-friendly Windows packages (x64 + arm64), `AGENTS.md` troubleshooting runbook for AI agents, diagnostics script, CI that installs on multiple Windows versions before releasing.
