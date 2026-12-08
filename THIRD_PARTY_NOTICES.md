# Third-party notices | 第三方组件说明

Release packages redistribute the following components **unmodified**, byte-identical to the URLs and SHA256 pinned in Hermes Agent's `pm/lock.json`, `install.ps1` and `install.sh`. Each package's `seed/seed-manifest.json` lists the exact file, upstream URL and SHA256.
发布包中的以下组件均为**未修改**的原样再分发，与 Hermes Agent `pm/lock.json` / `install.ps1` / `install.sh` 锁定的地址和 SHA256 完全一致；精确清单见每个包的 `seed/seed-manifest.json`。

| Component | License | Source |
|---|---|---|
| Hermes Agent (source checkout) | MIT | https://github.com/NousResearch/hermes-agent |
| Hermes official `install.ps1` / `install.sh` | MIT | https://hermesagent.com/install.ps1 · https://hermes-agent.nousresearch.com/install.sh |
| Git for Windows (PortableGit) | GPL-2.0 (+ bundled components) | https://github.com/git-for-windows/git (source: https://github.com/git-for-windows/git/releases) |
| FFmpeg (BtbN GPL build on Windows; martin-riedl.de build on macOS) | GPL-3.0 | https://github.com/BtbN/FFmpeg-Builds · https://ffmpeg.martin-riedl.de · source https://github.com/FFmpeg/FFmpeg |
| GitHub CLI (gh) | MIT | https://github.com/cli/cli |
| uv | MIT / Apache-2.0 | https://github.com/astral-sh/uv |
| Python (python-build-standalone) | PSF-2.0 (+ bundled components) | https://github.com/astral-sh/python-build-standalone |
| Node.js | MIT (+ bundled components) | https://github.com/nodejs/node |
| npm | Artistic-2.0 | https://github.com/npm/cli |
| pnpm | MIT | https://github.com/pnpm/pnpm |
| ripgrep | MIT / Unlicense | https://github.com/BurntSushi/ripgrep |
| Chromium (Chrome for Testing build) | BSD-3-Clause (+ bundled components) | https://chromium.googlesource.com/chromium/src |
| cua-driver | MIT | https://github.com/trycua/cua |

GPL components: corresponding source is available from the upstream source links above, at the exact versions named in `seed-manifest.json`. On request we will provide a copy of the corresponding source for any GPL binary we distributed, for at least three years after distribution — open an issue in this repository.
GPL 组件的对应源码可从上表上游地址按 `seed-manifest.json` 中的版本获取；如需我们提供对应源码副本，请在本仓库提 Issue（自分发之日起至少三年有效）。
