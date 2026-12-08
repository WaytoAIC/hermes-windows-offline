#!/bin/bash
# Hermes Agent macOS 一键安装入口（给人和 Agent 用）
# 自动：判断芯片 → 从 Release 下载对应安装包（GitHub 直连，慢就换国内加速镜像，
# 一律用 GitHub API 给的 SHA256 校验）→ 解压 → 运行包内 install-offline.sh。
#
# 用法（终端）：
#   bash bootstrap.sh                 # 人：装完进配置向导
#   bash bootstrap.sh --no-setup      # Agent：不进交互向导
#   bash bootstrap.sh --file ~/Downloads/Hermes-macOS-arm64-v0.23.6.tar.gz [--sha256 <hex>]   # 已从网盘等渠道下好
# 参数：
#   --tag latest|offline-vX.Y.Z   用哪个 Release（默认最新）
#   --dest <目录>                 解压位置（默认 ~/HermesSetup）
#   --file <路径> / --sha256 <hex>  跳过下载，用本地安装包
#   --proxies "前缀 前缀 ..."       GitHub 加速镜像前缀，默认 gh-proxy.com / ghproxy.net / ghfast.top
#   其余参数（--mirror --no-setup --skip-browser --skip-computer-use --online --no-persist-mirrors）原样传给 install-offline.sh
set -u
REPO='WaytoAIC/hermes-windows-offline'
TAG=latest DEST="$HOME/HermesSetup" FILE='' SHA='' PROXIES='https://gh-proxy.com/ https://ghproxy.net/ https://ghfast.top/'
PASS=()
while [ $# -gt 0 ]; do
    case "$1" in
        --tag) TAG="$2"; shift 2 ;;
        --dest) DEST="$2"; shift 2 ;;
        --file) FILE="$2"; shift 2 ;;
        --sha256) SHA="$(printf '%s' "$2" | tr 'A-F' 'a-f')"; shift 2 ;;
        --proxies) PROXIES="$2"; shift 2 ;;
        --mirror) PASS+=("$1" "$2"); shift 2 ;;
        --no-setup|--skip-browser|--skip-computer-use|--online|--no-persist-mirrors) PASS+=("$1"); shift ;;
        -h|--help) sed -n '2,16p' "$0"; exit 0 ;;
        *) echo "未知参数: $1" >&2; exit 2 ;;
    esac
done

say() { printf '\033[36m[bootstrap]\033[0m %s\n' "$1"; }
die() {
    printf '\033[31m[bootstrap] [X] [%s] %s\033[0m\n' "$1" "$2" >&2
    printf '\033[31m[bootstrap] 排障：读安装包里的 AGENTS.md，或仓库 https://github.com/%s 的 AGENTS.md\033[0m\n' "$REPO" >&2
    exit 1
}
hash_of() { shasum -a 256 "$1" | cut -d' ' -f1; }

# ---- 1. 系统与芯片
[ "$(uname -s)" = Darwin ] || die B01-OS "这个脚本只给 macOS 用；Windows 用 bootstrap.ps1，Linux 用官方 install.sh"
if [ "$(sysctl -n hw.optional.arm64 2>/dev/null)" = 1 ]; then ARCH=arm64; else ARCH=x64; fi
[ "$ARCH" = arm64 ] || [ "$(uname -m)" = x86_64 ] || die B02-ARCH "不支持的 CPU 架构 $(uname -m)"
say "系统 macOS $(sw_vers -productVersion)，芯片 $ARCH"

# ---- 2. 拿到安装包
if [ -n "$FILE" ]; then
    [ -f "$FILE" ] || die B10-FILE "找不到 $FILE"
    PKG_FILE="$(cd "$(dirname "$FILE")" && pwd -P)/$(basename "$FILE")"
    if [ -n "$SHA" ]; then
        [ "$(hash_of "$PKG_FILE")" = "$SHA" ] || die B11-HASH "安装包 SHA256 不符，文件损坏或被篡改"
        say "安装包 SHA256 校验通过"
    else
        say "[!] 未提供 --sha256，跳过整包校验（包内依赖仍会逐个校验）"
    fi
else
    if [ "$TAG" = latest ]; then API="https://api.github.com/repos/$REPO/releases/latest"; else API="https://api.github.com/repos/$REPO/releases/tags/$TAG"; fi
    say "查询 Release：$API"
    TMPJ="$(mktemp)"
    AUTH=(); [ -z "${GITHUB_TOKEN:-}" ] || AUTH=(-H "Authorization: Bearer ${GITHUB_TOKEN}")
    LIST=""
    if curl -fsSL --connect-timeout 15 -m 30 -H 'Accept: application/vnd.github+json' -H 'User-Agent: hermes-offline-bootstrap' ${AUTH[@]+"${AUTH[@]}"} "$API" -o "$TMPJ"; then
        # macOS 不一定有 python / jq：用系统自带的 JavaScript（osascript）解析 JSON
        LIST="$(osascript -l JavaScript -e 'ObjC.import("Foundation"); function run(argv){ var s=$.NSString.stringWithContentsOfFileEncodingError(argv[0], $.NSUTF8StringEncoding, null).js; var r=JSON.parse(s); var o=["TAG\t"+r.tag_name]; (r.assets||[]).forEach(function(a){ o.push([a.name,(a.digest||"").replace(/^sha256:/,""),a.size,a.browser_download_url].join("\t")); }); return o.join("\n"); }' "$TMPJ" 2>/dev/null)"
    fi
    rm -f "$TMPJ"
    if [ -n "$LIST" ]; then
        REL_TAG="$(printf '%s\n' "$LIST" | awk -F '\t' '$1=="TAG"{print $2}')"
        ROW="$(printf '%s\n' "$LIST" | awk -F '\t' -v a="$ARCH" '$1 ~ "^Hermes-macOS-" a "-.*\\.tar\\.gz$" {print; exit}')"
        [ -n "$ROW" ] || die B21-ASSET "Release ${REL_TAG:-?} 里没有 macOS $ARCH 安装包"
        NAME="$(printf '%s' "$ROW" | cut -f1)"; WANT="$(printf '%s' "$ROW" | cut -f2)"
        SIZE="$(printf '%s' "$ROW" | cut -f3)"; URL="$(printf '%s' "$ROW" | cut -f4)"
    else
        # API 不通或被限流（教室共用出口 IP 时常见 403）：改从 github.com 网页拿版本号，按命名规则拼出文件名
        say "[!] GitHub API 不可用，改从 github.com 获取版本信息"
        if [ "$TAG" = latest ]; then
            REL_TAG="$(curl -fsSI --connect-timeout 15 -m 30 "https://github.com/$REPO/releases/latest" 2>/dev/null \
                | tr -d '\r' | sed -n 's#^[Ll]ocation:.*/releases/tag/\([^/]*\)$#\1#p' | tail -n 1)"
        else
            REL_TAG="$TAG"
        fi
        printf '%s' "$REL_TAG" | grep -Eq '^offline-v[0-9]+\.[0-9]+\.[0-9]+$' \
            || die B20-API "连不上 GitHub。请从网盘等渠道下载 Hermes-macOS-$ARCH-*.tar.gz，再用 --file 运行本脚本"
        NAME="Hermes-macOS-$ARCH-${REL_TAG#offline-}.tar.gz"
        URL="https://github.com/$REPO/releases/download/$REL_TAG/$NAME"
        SIZE=0 WANT=""
    fi
    if ! printf '%s' "$WANT" | grep -Eq '^[0-9a-f]{64}$'; then
        # 校验值只从 github.com 本站取（不走加速镜像），镜像下载的文件必须与它一致
        WANT="$(curl -fsSL --connect-timeout 15 -m 30 "$URL.sha256" 2>/dev/null | cut -d' ' -f1 | tr 'A-F' 'a-f')"
    fi
    printf '%s' "$WANT" | grep -Eq '^[0-9a-f]{64}$' || die B22-DIGEST "拿不到官方 SHA256，出于安全不下载（镜像无法校验）"
    if [ "$SIZE" -gt 0 ]; then say "Release ${REL_TAG}：${NAME}（$((SIZE / 1048576)) MB）"; else say "Release ${REL_TAG}：${NAME}"; fi

    DL="$HOME/Downloads"; [ -d "$DL" ] || DL="${TMPDIR:-/tmp}"
    PKG_FILE="$DL/$NAME"
    if [ -f "$PKG_FILE" ] && [ "$(hash_of "$PKG_FILE")" = "$WANT" ]; then
        say "已有完整的下载文件，跳过下载"
    else
        okdl=false
        for src in "$URL" $(for p in $PROXIES; do printf '%s ' "${p%/}/$URL"; done); do
            say "下载：$src"
            # 直连给 5 分钟试速度；不行就换镜像（-C - 断点续传，换源不丢已下部分）
            if [ "$src" = "$URL" ]; then lim=300; else lim=3600; fi
            curl -L -C - --fail --retry 3 --retry-delay 5 --connect-timeout 20 -m "$lim" -o "$PKG_FILE" "$src" || true
            if [ -f "$PKG_FILE" ] && [ "$(hash_of "$PKG_FILE")" = "$WANT" ]; then okdl=true; break; fi
            have="$(stat -f %z "$PKG_FILE" 2>/dev/null || echo 0)"
            [ "$SIZE" -eq 0 ] || [ "$have" -lt "$SIZE" ] || rm -f "$PKG_FILE"   # 完整但哈希不对 = 坏/被篡改，丢掉
            say "[!] 这个来源没完成，换下一个"
        done
        [ "$okdl" = true ] || die B23-DOWNLOAD "所有来源都下载失败。请手动下载后用 --file 运行"
        say "下载完成，SHA256 校验通过"
    fi
fi

# ---- 3. 解压
NAME="$(basename "$PKG_FILE")"; NAME="${NAME%.tar.gz}"
case "$NAME" in Hermes-macOS-"$ARCH"-*) ;; *) die B02-ARCH "$NAME 不是给这台 Mac（${ARCH}）的安装包" ;; esac
PKG="$DEST/$NAME"
if [ ! -f "$PKG/install-offline.sh" ]; then
    say "解压到 $DEST ..."
    mkdir -p "$DEST"
    tar -xzf "$PKG_FILE" -C "$DEST" || die B30-UNZIP "解压失败（磁盘空间？）"
fi
[ -f "$PKG/install-offline.sh" ] || die B30-UNZIP "解压后找不到 $PKG/install-offline.sh"

# ---- 4. 安装
say "运行安装器：$PKG/install-offline.sh"
/bin/bash "$PKG/install-offline.sh" ${PASS[@]+"${PASS[@]}"} || die B40-INSTALL "安装器失败。日志：$PKG/logs/install-*.log；诊断：bash $PKG/diagnose.sh"
say "全部完成。打开新的终端窗口输入 hermes 即可使用。"
exit 0
