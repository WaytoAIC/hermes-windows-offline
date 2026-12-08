#!/bin/bash
# Hermes Agent macOS 离线/国内加速安装包 —— 主脚本
# 用法（推荐）：打开「终端」，输入 bash 加一个空格，把本文件拖进终端窗口，回车。
#   bash install-offline.sh [选项]
# 选项：
#   --mirror tuna|aliyun|ustc|none   Python 包镜像（默认 tuna 清华；none = 直连 PyPI）
#   --online                         不锁定在包内版本，安装时联网查最新稳定版（GitHub 通才用）
#   --skip-browser                   不装内置浏览器（Chromium）
#   --skip-computer-use              不装电脑操控驱动（cua-driver）
#   --no-persist-mirrors             镜像设置只本次生效，不写进 ~/.zshrc 等启动文件
#   --no-setup                       装完不进入 hermes setup 配置向导
# 注意：macOS 自带 bash 3.2，本脚本只用 3.2 支持的语法。
set -u

PACK_VERSION='@@PACK_VERSION@@'
PACK_COMMIT='@@PACK_COMMIT@@'
PACK_ARCH='@@ARCH@@'
UV_VERSION='@@UV_VERSION@@'
PY_BUILD='@@PY_BUILD@@'

ORIG_ARGS=("$@")
MIRROR=tuna ONLINE=false SKIP_BROWSER=false SKIP_CU=false PERSIST=true NO_SETUP=false
while [ $# -gt 0 ]; do
    case "$1" in
        --mirror) MIRROR="${2:-}"; shift 2 ;;
        --online) ONLINE=true; shift ;;
        --skip-browser) SKIP_BROWSER=true; shift ;;
        --skip-computer-use) SKIP_CU=true; shift ;;
        --no-persist-mirrors) PERSIST=false; shift ;;
        --no-setup) NO_SETUP=true; shift ;;
        -h|--help) sed -n '2,12p' "$0"; exit 0 ;;
        *) echo "未知参数: $1（--help 看用法）" >&2; exit 2 ;;
    esac
done
case "$MIRROR" in tuna|aliyun|ustc|none) ;; *) echo "--mirror 只能是 tuna/aliyun/ustc/none" >&2; exit 2 ;; esac

ROOT="$(cd "$(dirname "$0")" && pwd -P)"
SEED="$ROOT/seed"
LOG_DIR="$ROOT/logs"
mkdir -p "$LOG_DIR"
LOG_FILE="$LOG_DIR/install-$(date +%Y%m%d-%H%M%S).log"

if [ -t 1 ]; then C_C=$'\033[36m' C_G=$'\033[32m' C_Y=$'\033[33m' C_R=$'\033[31m' C_N=$'\033[0m'; else C_C='' C_G='' C_Y='' C_R='' C_N=''; fi
log()  { local l; l="[$(date +%H:%M:%S)] $1"; printf '%s%s%s\n' "${2:-$C_C}" "$l" "$C_N"; printf '%s\n' "$l" >> "$LOG_FILE"; }
ok()   { log "[OK] $1" "$C_G"; }
warn() { log "[!] $1" "$C_Y"; }
die()  {
    log "[X] [$1] $2" "$C_R"
    log "安装中止。请把 logs 文件夹里最新的 install-*.log 发给老师，或让你的 AI 助手读 AGENTS.md 排查（错误码 $1）。" "$C_R"
    exit 1
}
# 把命令输出只写进日志（安静模式）
quiet() { "$@" >> "$LOG_FILE" 2>&1; }

log "Hermes Agent macOS 离线安装包 ${PACK_VERSION}（日志: ${LOG_FILE}）"

# ---------------------------------------------------------------- 0. 预检
[ "$(uname -s)" = Darwin ] || die E01-OS "这个包只给 macOS 用。Linux 请用官方 install.sh，Windows 请用 Hermes-Windows 包。"
# Apple 芯片的 Mac 上，用 Rosetta（转译）打开的终端会把自己当成 Intel：切回原生再跑
if [ "$(sysctl -n sysctl.proc_translated 2>/dev/null)" = 1 ] && [ -z "${HERMES_PACK_REEXEC:-}" ]; then
    log "检测到终端运行在 Rosetta 转译下，切换到 Apple 芯片原生模式重新运行"
    HERMES_PACK_REEXEC=1 exec arch -arm64 /bin/bash "$0" ${ORIG_ARGS[@]+"${ORIG_ARGS[@]}"}
fi
case "$(uname -m)" in
    arm64) ARCH=arm64 PY_ARCH=aarch64 ;;
    x86_64) ARCH=x64 PY_ARCH=x86_64 ;;
    *) die E02-ARCH "不支持的 CPU 架构: $(uname -m)" ;;
esac
TARGET="darwin-$ARCH"
MAC_VER="$(sw_vers -productVersion 2>/dev/null)"
log "系统: macOS $MAC_VER  架构 $TARGET  bash $BASH_VERSION"
if [ "$ARCH" != "$PACK_ARCH" ]; then
    if [ "$ARCH" = arm64 ]; then
        die E02-ARCH "这台是 Apple 芯片（M 系列）的 Mac，请下载 Hermes-macOS-arm64 安装包，不是 $PACK_ARCH 的。"
    else
        die E02-ARCH "这台是 Intel 芯片的 Mac，请下载 Hermes-macOS-x64 安装包，不是 $PACK_ARCH 的。"
    fi
fi
MAC_MAJOR="${MAC_VER%%.*}"
MAC_MINOR="$(printf '%s' "$MAC_VER" | cut -d. -f2)"; MAC_MINOR="${MAC_MINOR:-0}"
if [ "${MAC_MAJOR:-0}" -lt 12 ]; then
    die E01-OS "需要 macOS 12 或更新版本（当前 ${MAC_VER}）。请先在「系统设置 → 通用 → 软件更新」里升级。"
elif [ "$MAC_MAJOR" -lt 13 ] || { [ "$MAC_MAJOR" -eq 13 ] && [ "$MAC_MINOR" -lt 5 ]; }; then
    warn "macOS $MAC_VER 偏旧，Node.js 26 官方要求 13.5 以上，浏览器、前端相关功能可能装不上；能升级系统最好先升级"
fi

export HERMES_HOME="${HERMES_HOME:-$HOME/.hermes}"
INSTALL_DIR="$HERMES_HOME/hermes-agent"
STORE="${HERMES_RUNTIME_DIR:-$HERMES_HOME/tools}"
log "安装位置: $INSTALL_DIR"

mkdir -p "$HERMES_HOME"
FREE_KB="$(df -Pk "$HERMES_HOME" | awk 'NR==2 {print $4}')"
if [ -n "$FREE_KB" ] && [ "$FREE_KB" -lt 6291456 ]; then
    die E03-DISK "磁盘剩余 $((FREE_KB / 1048576)) GB，至少需要 6 GB。清理后重试。"
fi
[ -f "$SEED/seed-manifest.tsv" ] || die E04-PACK "安装包不完整：找不到 seed/seed-manifest.tsv。请完整解压整个压缩包再运行。"

# 浏览器下载的文件带「隔离」标记，macOS 会拦截里面的程序运行；这里统一去掉（只动本安装包目录）
xattr -dr com.apple.quarantine "$ROOT" 2>/dev/null || true

# ---------------------------------------------------------------- 1. 校验安装包
log "校验安装包文件完整性（SHA256）..."
COUNT=0
while IFS="$(printf '\t')" read -r pkg _ sha file; do
    [ -n "$pkg" ] || continue
    p="$SEED/tools/fetch-$sha/$file"
    [ -f "$p" ] || die E05-SEED "缺文件 ${p}，请重新完整解压安装包"
    h="$(shasum -a 256 "$p" | cut -d' ' -f1)"
    [ "$h" = "$sha" ] || die E05-SEED "文件损坏 ${file}（哈希不符）。请重新下载安装包。"
    COUNT=$((COUNT + 1))
done < "$SEED/seed-manifest.tsv"
ok "$COUNT 个依赖文件校验通过"
seed_file() {  # $1 包名 -> 包内文件路径（没有就输出空）
    awk -F '\t' -v p="$1" '$1 == p { print $3 "\t" $4; exit }' "$SEED/seed-manifest.tsv" | {
        IFS="$(printf '\t')" read -r sha file && [ -n "$sha" ] && printf '%s' "$SEED/tools/fetch-$sha/$file"
    }
}

# ---------------------------------------------------------------- 2. 国内镜像
case "$MIRROR" in
    tuna) PIP_URL='https://pypi.tuna.tsinghua.edu.cn/simple' ;;
    aliyun) PIP_URL='https://mirrors.aliyun.com/pypi/simple/' ;;
    ustc) PIP_URL='https://mirrors.ustc.edu.cn/pypi/simple' ;;
    none) PIP_URL='' ;;
esac
PERSIST_LINES=""
set_env() {  # $1 变量名 $2 值。用户自己设过的保留
    local cur
    eval "cur=\"\${$1:-}\""
    if [ -n "$cur" ]; then log "保留你已有的 $1=$cur"; return 0; fi
    export "$1=$2"
    PERSIST_LINES="${PERSIST_LINES}export $1=\"$2\"
"
    log "设置 $1=$2"
}
set_env npm_config_registry 'https://registry.npmmirror.com/'
set_env UV_HTTP_TIMEOUT 300
set_env UV_HTTP_RETRIES 5
set_env UV_CONCURRENT_DOWNLOADS 4
[ -z "$PIP_URL" ] || set_env PIP_INDEX_URL "$PIP_URL"
if [ "$PERSIST" = true ] && [ -n "$PERSIST_LINES" ]; then
    # zsh 是 macOS 默认 shell，总是写；bash 只写已存在的启动文件（新建 .bash_profile 会让 .profile 失效）
    rcs="$HOME/.zshrc"
    if [ -f "$HOME/.bash_profile" ]; then rcs="$rcs $HOME/.bash_profile"; elif [ -f "$HOME/.profile" ]; then rcs="$rcs $HOME/.profile"; fi
    for rc in $rcs; do
        if [ -f "$rc" ] && grep -q '# >>> Hermes 国内镜像 >>>' "$rc" 2>/dev/null; then continue; fi
        printf '\n# >>> Hermes 国内镜像 >>>\n%s# <<< Hermes 国内镜像 <<<\n' "$PERSIST_LINES" >> "$rc" \
            && log "镜像设置已写入 ${rc}（以后 hermes update 也走国内源）"
    done
fi

# ---------------------------------------------------------------- 3. 预置依赖缓存
mkdir -p "$STORE"
log "预置依赖到 $STORE ..."
while IFS="$(printf '\t')" read -r pkg _ sha file; do
    [ -n "$pkg" ] || continue
    dst="$STORE/fetch-$sha"
    [ -f "$dst/$file" ] && continue
    rm -rf "$dst"; mkdir -p "$dst"
    cp "$SEED/tools/fetch-$sha/$file" "$dst/$file" || die E05-SEED "复制 $file 失败（磁盘满？）"
done < "$SEED/seed-manifest.tsv"
ok "依赖缓存就位（官方安装器命中缓存就不会再去 GitHub 下载）"

# uv：官方脚本只认 <store>/uv-<版本>-<平台>/uv
UV_DIR="$STORE/uv-$UV_VERSION-$TARGET"
UV="$UV_DIR/uv"
if [ ! -x "$UV" ]; then
    tgz="$(seed_file uv)"
    [ -n "$tgz" ] || die E10-UV "安装包里没有 uv"
    tmp="$(mktemp -d)"
    tar -o -xzf "$tgz" -C "$tmp" || die E10-UV "uv 解压失败"
    mkdir -p "$UV_DIR"
    for b in uv uvx; do
        f="$(find "$tmp" -name "$b" -type f | head -n1)"
        [ -z "$f" ] || { mv "$f" "$UV_DIR/$b"; chmod +x "$UV_DIR/$b"; }
    done
    rm -rf "$tmp"
fi
"$UV" --version >/dev/null 2>&1 || die E10-UV "uv 无法运行（见 AGENTS.md：安全设置 / 隔离标记）"
ok "uv $UV_VERSION 就位"

# git：Mac 上用系统自带的（来自 Apple 的「命令行开发者工具」）。没有就弹窗安装并等待
git_ok() { command -v git >/dev/null 2>&1 && git --version >/dev/null 2>&1; }
if ! git_ok; then
    log "这台 Mac 还没有 git，需要先安装 Apple 的「命令行开发者工具」（约 1-2 GB，走苹果国内 CDN，通常 5-20 分钟）"
    xcode-select --install >> "$LOG_FILE" 2>&1 || true
    if [ ! -t 0 ]; then
        die E11-GIT "没有 git。请运行 xcode-select --install，在弹窗里点「安装」并同意协议，装完再运行本安装包。"
    fi
    log "请在弹出的窗口里点「安装」并同意协议。本脚本会自动等它装完（最多 40 分钟）..." "$C_Y"
    waited=0
    while ! git_ok; do
        [ "$waited" -lt 2400 ] || die E11-GIT "等了 40 分钟命令行开发者工具还没装好。装完后重新运行本安装包即可。"
        sleep 10; waited=$((waited + 10))
        [ $((waited % 120)) -ne 0 ] || log "还在等命令行开发者工具安装（已 $((waited / 60)) 分钟）"
    done
fi
ok "git 就位：$(git --version)"

# 引导用 Python：uv 从「镜像目录」装，镜像目录先指向包内文件，失败再试 npmmirror，最后回落官方
PY_REQ="cpython-3.14-macos-$PY_ARCH-none"
if ! "$UV" python find --managed-python --no-project "$PY_REQ" >/dev/null 2>&1; then
    # uv 装的是 python-build-standalone 的 stripped 版（与 PM 用的 install_only 不是同一个文件），包内单独带了一份
    py_file="$(seed_file python-bootstrap)"
    mirror_dir="$(mktemp -d)"
    sources=""
    if [ -n "$py_file" ]; then
        mkdir -p "$mirror_dir/$PY_BUILD"
        cp "$py_file" "$mirror_dir/$PY_BUILD/"
        sources="file://$mirror_dir"
    fi
    sources="$sources https://registry.npmmirror.com/-/binary/python-build-standalone OFFICIAL"
    py_ok=false
    for src in $sources; do
        if [ "$src" = OFFICIAL ]; then unset UV_PYTHON_INSTALL_MIRROR; label='官方 GitHub'; else export UV_PYTHON_INSTALL_MIRROR="$src"; label="$src"; fi
        log "安装引导 Python 3.14（来源: ${label}）"
        if quiet "$UV" python install --no-bin --no-registry "$PY_REQ"; then py_ok=true; break; fi
        warn "这一来源失败，换下一个"
    done
    unset UV_PYTHON_INSTALL_MIRROR
    rm -rf "$mirror_dir"
    [ "$py_ok" = true ] || die E12-PY "引导 Python 安装失败（三个来源都不通），见日志"
fi
ok "引导 Python 就位"

# ---------------------------------------------------------------- 4. 源码
if [ ! -d "$INSTALL_DIR/.git" ]; then
    if [ -e "$INSTALL_DIR" ] && [ -n "$(ls -A "$INSTALL_DIR" 2>/dev/null)" ]; then
        die E20-DIR "$INSTALL_DIR 已存在且不是 Hermes 目录。把它改名挪走后重试。"
    fi
    log "释放 Hermes Agent $PACK_VERSION 源码..."
    mkdir -p "$INSTALL_DIR"
    quiet unzip -q -o "$SEED/hermes-agent-git.zip" -d "$INSTALL_DIR" || die E21-SRC "源码解压失败，见日志"
    git -C "$INSTALL_DIR" config --unset core.longpaths 2>/dev/null || true
    quiet git -C "$INSTALL_DIR" -c advice.detachedHead=false checkout -q -f --detach "$PACK_VERSION" || die E21-SRC "源码检出失败，见日志"
    head="$(git -C "$INSTALL_DIR" rev-parse HEAD 2>/dev/null)"
    [ "$head" = "$PACK_COMMIT" ] || die E21-SRC "源码版本不符：$head"
    ok "源码 $PACK_VERSION 就位"
else
    log "检测到已有安装，交给官方安装器修复/升级"
fi

# 锁定 stable 通道：官方安装器就不会再联网查「最新版本」（被墙时会卡很久）
CFG="$HERMES_HOME/config.yaml"
if [ "$ONLINE" = false ] && [ ! -f "$CFG" ]; then
    full="$(cd "$INSTALL_DIR" && pwd -P)"
    id="$(printf '%s' "$full" | shasum -a 256 | cut -c1-16)"
    if [ -f "$INSTALL_DIR/cli-config.yaml.example" ]; then
        cp "$INSTALL_DIR/cli-config.yaml.example" "$CFG"
        [ -z "$(tail -c1 "$CFG")" ] || printf '\n' >> "$CFG"
    else
        : > "$CFG"
    fi
    printf "\nupdate:\n  installs:\n    %s:\n      path: '%s'\n      channel: stable\n" "$id" "$(printf '%s' "$full" | sed "s/'/''/g")" >> "$CFG"
    ok "已写入 config.yaml（更新通道 = stable）"
fi

# ---------------------------------------------------------------- 5. 跑官方安装器
set -- --non-interactive
[ "$SKIP_BROWSER" = false ] || set -- "$@" --skip-browser
[ "$SKIP_CU" = false ] || set -- "$@" --skip-computer-use
log "运行官方安装器（依赖已预置；Python 包走 $MIRROR 镜像，前端包走 npmmirror）。首次约 5-20 分钟..."
/bin/bash "$ROOT/official/install.sh" "$@" 2>&1 | tee -a "$LOG_FILE"
code="${PIPESTATUS[0]}"
[ "$code" -eq 0 ] || die E30-OFFICIAL "官方安装器失败（退出码 ${code}）。日志里最后一个 ✗ 行就是原因。"

# ---------------------------------------------------------------- 6. 验证
HERMES=""
for c in "$HOME/.local/bin/hermes" "$INSTALL_DIR/.hermes/bin/hermes"; do
    if [ -x "$c" ]; then HERMES="$c"; break; fi
done
[ -n "$HERMES" ] || die E40-VERIFY "安装器显示成功，但找不到 hermes 命令（~/.local/bin/hermes）"
ver="$("$HERMES" --version 2>&1 | tr '\n' ' ')"
ok "安装完成：$ver"
log "以后打开【新的】终端窗口，直接输入 hermes 即可使用。"
log "全部完成" "$C_G"

if [ "$NO_SETUP" = false ] && [ -t 0 ]; then
    log "进入配置向导（填模型 API Key）。不想现在配，按 Ctrl+C，以后运行 hermes setup。" "$C_G"
    "$HERMES" setup
fi
exit 0
