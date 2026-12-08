#!/usr/bin/env python3
"""Build Hermes Agent Windows offline packages (x64 / arm64).

    python3 -I tools/build.py --version latest --out dist

Steps: resolve release tag -> shallow-clone the tag and zip its .git -> fetch the
official install.ps1 -> download every Windows artifact the default install
needs (pm/lock.json + install.ps1 bootstrap pins), verifying SHA256, GitHub
first then the official hermes-assets mirror -> render package/ templates ->
one zip per arch + .sha256 + build-info.json.
Stdlib only, so it runs on any CI image.
"""
from __future__ import annotations

import argparse
import datetime as dt
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import time
import urllib.request
import zipfile
from pathlib import Path

REPO = "NousResearch/hermes-agent"
INSTALL_PS1 = "https://hermesagent.com/install.ps1"
MIRROR = "https://hermes-assets.nousresearch.com/upstream/sha256/"
# Packages the default Windows install pulls (llama.cpp / whisper / bws / just are opt-in).
WANT = {"uv", "git", "python", "node", "npm", "pnpm", "ripgrep", "chromium", "cua-driver", "ffmpeg", "gh"}
ROOT = Path(__file__).resolve().parent.parent
TEMPLATE_FILES = ["Install-Hermes.bat", "Diagnose-Hermes.bat", "install-offline.ps1", "diagnose.ps1", "AGENTS.md", "README.txt"]


def log(msg: str) -> None:
    print(f"[build] {msg}", flush=True)


def http_get(url: str, *, accept: str | None = None, timeout: int = 60) -> bytes:
    headers = {"User-Agent": "hermes-windows-offline-builder"}
    if accept:
        headers["Accept"] = accept
    token = os.environ.get("GITHUB_TOKEN") or os.environ.get("GH_TOKEN")
    if token and url.startswith("https://api.github.com/"):
        headers["Authorization"] = f"Bearer {token}"
    with urllib.request.urlopen(urllib.request.Request(url, headers=headers), timeout=timeout) as r:
        return r.read()


def sha256_file(p: Path) -> str:
    h = hashlib.sha256()
    with open(p, "rb") as f:
        for block in iter(lambda: f.read(1 << 20), b""):
            h.update(block)
    return h.hexdigest()


def download(url: str, sha: str, dest: Path) -> None:
    if dest.exists() and sha256_file(dest) == sha:
        return
    dest.parent.mkdir(parents=True, exist_ok=True)
    for src in (url, MIRROR + sha):
        for attempt in range(3):
            r = subprocess.run(["curl", "-fsSL", "--retry", "3", "--connect-timeout", "30", "-m", "3600", "-o", str(dest), src])
            if r.returncode == 0 and sha256_file(dest) == sha:
                return
            time.sleep(3 * (attempt + 1))
        log(f"  source failed: {src}")
    raise SystemExit(f"cannot download {url} with sha256 {sha}")


def resolve_release(version: str) -> dict:
    if version == "latest":
        rel = json.loads(http_get(f"https://api.github.com/repos/{REPO}/releases/latest", accept="application/vnd.github+json"))
    else:
        rel = json.loads(http_get(f"https://api.github.com/repos/{REPO}/releases/tags/{version}", accept="application/vnd.github+json"))
    return {"tag": rel["tag_name"], "date": (rel.get("published_at") or "")[:10]}


def parse_ps1_pins(text: str) -> tuple[dict, list[tuple]]:
    """Bootstrap pins baked into install.ps1 (uv / git), which it looks up in its own store slots."""
    versions = {
        "uv": re.search(r'\$script:UvPinVersion\s*=\s*"([^"]+)"', text).group(1),
        "git": re.search(r'\$script:GitPinVersion\s*=\s*"([^"]+)"', text).group(1),
    }
    rows = []
    for pkg, var in (("uv", "UvPinFiles"), ("git", "GitPinFiles")):
        block = re.search(r"\$script:" + var + r"\s*=\s*@\{(.*?)\n\}", text, re.S).group(1)
        for target, body in re.findall(r'"(win32-(?:x64|arm64))"\s*=\s*@\{(.*?)\}', block, re.S):
            url = re.search(r'Url\s*=\s*"([^"]+)"', body).group(1)
            sha = re.search(r'Sha256\s*=\s*"([0-9a-f]{64})"', body).group(1)
            rows.append((pkg, target, url, sha))
    return versions, rows


def lock_rows(lock: dict) -> list[tuple]:
    rows = []
    for name, pkg in lock["packages"].items():
        if name not in WANT:
            continue
        for target, art in (pkg.get("artifacts") or {}).items():
            if not (target.startswith("win32-") or target == "any"):
                continue
            for a in art if isinstance(art, list) else [art]:
                if isinstance(a, dict) and "url" in a and "sha256" in a:
                    rows.append((name, target, a["url"], a["sha256"]))
    return rows


def git(*args: str, cwd: Path | None = None) -> str:
    return subprocess.run(["git", *args], cwd=cwd, check=True, capture_output=True, text=True).stdout.strip()


def zip_dir(src_parent: Path, top: str, dest: Path) -> None:
    stored = (".zip", ".gz", ".tgz", ".exe", ".7z")
    with zipfile.ZipFile(dest, "w", zipfile.ZIP_DEFLATED, compresslevel=6) as zf:
        for dp, _, fns in os.walk(src_parent / top):
            for fn in sorted(fns):
                full = Path(dp) / fn
                arc = full.relative_to(src_parent).as_posix()
                zf.write(full, arc, compress_type=zipfile.ZIP_STORED if fn.endswith(stored) else zipfile.ZIP_DEFLATED)


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--version", default="latest", help="release tag like v0.23.6, or 'latest'")
    ap.add_argument("--out", default="dist")
    ap.add_argument("--work", default="work")
    ap.add_argument("--arches", default="x64,arm64")
    a = ap.parse_args()
    out, work = Path(a.out).resolve(), Path(a.work).resolve()
    out.mkdir(parents=True, exist_ok=True)
    work.mkdir(parents=True, exist_ok=True)

    rel = resolve_release(a.version)
    tag = rel["tag"]
    log(f"release {tag} ({rel['date']})")

    repo = work / "repo"
    if repo.exists():
        shutil.rmtree(repo)
    subprocess.run(["git", "-c", "advice.detachedHead=false", "clone", "-q", "--depth", "1", "--branch", tag,
                    f"https://github.com/{REPO}.git", str(repo)], check=True)
    commit = git("rev-parse", "HEAD", cwd=repo)
    git("config", "remote.origin.fetch", "+refs/heads/*:refs/remotes/origin/*", cwd=repo)
    git("config", "core.longpaths", "true", cwd=repo)
    lock = json.loads((repo / "pm" / "lock.json").read_text(encoding="utf-8-sig"))
    git_zip = work / "hermes-agent-git.zip"
    if git_zip.exists():
        git_zip.unlink()
    with zipfile.ZipFile(git_zip, "w", zipfile.ZIP_DEFLATED, compresslevel=6) as zf:
        for dp, _, fns in os.walk(repo / ".git"):
            for fn in fns:
                full = Path(dp) / fn
                zf.write(full, full.relative_to(repo).as_posix())
    log(f"source {commit[:12]} -> {git_zip.stat().st_size // 1_000_000} MB")

    ps1 = http_get(INSTALL_PS1, timeout=120)
    (work / "install.ps1").write_bytes(ps1)
    pin_versions, pin_rows = parse_ps1_pins(ps1.decode("utf-8-sig"))
    py_build = lock["packages"]["python"]["version"].split("+", 1)[1]
    rows = lock_rows(lock)
    known = {(r[0], r[1], r[3]) for r in rows}
    rows += [r for r in pin_rows if (r[0], r[1], r[3]) not in known]
    lock_uv, lock_git = lock["packages"]["uv"]["version"], lock["packages"]["git"]["version"]
    if (lock_uv, lock_git) != (pin_versions["uv"], pin_versions["git"]):
        log(f"NOTE install.ps1 pins uv {pin_versions['uv']} / git {pin_versions['git']}, lock has uv {lock_uv} / git {lock_git}; both are seeded")

    # uv's `python install` (the bootstrap interpreter) fetches the *stripped* build of the same
    # python-build-standalone release, which pm/lock.json does not pin. Seed it too, digest from GitHub.
    try:
        pbs = json.loads(http_get(f"https://api.github.com/repos/astral-sh/python-build-standalone/releases/tags/{py_build}",
                                  accept="application/vnd.github+json", timeout=120))
        digests = {a["name"]: (a.get("digest") or "").removeprefix("sha256:") for a in pbs.get("assets", [])}
        for name, target, url, sha in [r for r in rows if r[0] == "python" and r[1].startswith("win32-")]:
            stripped = url.rsplit("/", 1)[-1].replace("install_only.tar.gz", "install_only_stripped.tar.gz")
            d = digests.get(stripped, "")
            if re.fullmatch(r"[0-9a-f]{64}", d):
                rows.append(("python-bootstrap", target, url.rsplit("/", 1)[0] + "/" + stripped, d))
            else:
                log(f"NOTE no digest for {stripped}; bootstrap Python will download online")
    except Exception as exc:  # noqa: BLE001 - optional speed-up only
        log(f"NOTE cannot list python-build-standalone {py_build}: {exc}; bootstrap Python will download online")

    cache = work / "artifacts"
    for name, target, url, sha in rows:
        fn = url.rsplit("/", 1)[-1]
        log(f"artifact {name:<10} {target:<12} {fn}")
        download(url, sha, cache / sha / fn)

    build_date = dt.date.today().isoformat()
    values = {
        "@@PACK_VERSION@@": tag, "@@PACK_COMMIT@@": commit, "@@PACK_COMMIT_SHORT@@": commit[:12],
        "@@RELEASE_DATE@@": rel["date"], "@@UV_VERSION@@": pin_versions["uv"], "@@GIT_VERSION@@": pin_versions["git"],
        "@@PY_BUILD@@": py_build, "@@BUILD_DATE@@": build_date,
    }
    info = {"tag": tag, "commit": commit, "release_date": rel["date"], "build_date": build_date,
            "uv": pin_versions["uv"], "git": pin_versions["git"], "python_build": py_build, "packages": {}}

    for arch in [x.strip() for x in a.arches.split(",") if x.strip()]:
        target = f"win32-{arch}"
        name = f"Hermes-Windows-{arch}-{tag}"
        stage = work / "stage"
        if stage.exists():
            shutil.rmtree(stage)
        root = stage / name
        (root / "seed" / "tools").mkdir(parents=True)
        (root / "official").mkdir()
        for f in TEMPLATE_FILES:
            raw = (ROOT / "package" / f).read_bytes()
            text = raw.decode("utf-8")
            for k, v in values.items():
                text = text.replace(k, v)
            if "@@" in text:
                raise SystemExit(f"unrendered placeholder in {f}")
            (root / f).write_bytes(text.encode("utf-8"))
        shutil.copy2(work / "install.ps1", root / "official" / "install.ps1")
        for f in ("LICENSE", "THIRD_PARTY_NOTICES.md"):
            shutil.copy2(ROOT / f, root / f)
        shutil.copy2(git_zip, root / "seed" / "hermes-agent-git.zip")
        manifest = []
        for pkg, t, url, sha in rows:
            if t not in (target, "any"):
                continue
            fn = url.rsplit("/", 1)[-1]
            d = root / "seed" / "tools" / f"fetch-{sha}"
            d.mkdir(exist_ok=True)
            if not (d / fn).exists():
                os.link(cache / sha / fn, d / fn)
            manifest.append({"package": pkg, "target": t, "file": fn, "sha256": sha, "url": url,
                             "size": (d / fn).stat().st_size, "ok": True})
        missing = {"uv", "git", "python"} - {m["package"] for m in manifest}
        if missing:
            raise SystemExit(f"{target}: missing required artifacts {sorted(missing)}")
        (root / "seed" / "seed-manifest.json").write_text(json.dumps(manifest, indent=1), encoding="utf-8")
        z = out / f"{name}.zip"
        if z.exists():
            z.unlink()
        zip_dir(stage, name, z)
        digest = sha256_file(z)
        (out / f"{name}.zip.sha256").write_text(f"{digest}  {name}.zip\n", encoding="utf-8")
        info["packages"][arch] = {"file": z.name, "bytes": z.stat().st_size, "sha256": digest, "artifacts": len(manifest)}
        log(f"package {z.name}: {z.stat().st_size // 1_000_000} MB, {len(manifest)} artifacts, sha256 {digest}")
        shutil.rmtree(stage)

    (out / "build-info.json").write_text(json.dumps(info, indent=1, ensure_ascii=False), encoding="utf-8")
    gh_out = os.environ.get("GITHUB_OUTPUT")
    if gh_out:
        with open(gh_out, "a", encoding="utf-8") as f:
            f.write(f"tag={tag}\n")


if __name__ == "__main__":
    sys.exit(main())
