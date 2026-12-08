#!/bin/bash
# Hermes Agent macOS 安装诊断：只读，不改任何东西。报告存到 logs/diagnose-*.txt
# 用法：bash diagnose.sh
set -u
ROOT="$(cd "$(dirname "$0")" && pwd -P)"
mkdir -p "$ROOT/logs"
OUT="$ROOT/logs/diagnose-$(date +%Y%m%d-%H%M%S).txt"
HH="${HERMES_HOME:-$HOME/.hermes}"
ID="$HH/hermes-agent"
sec() { printf '\n==== %s ====\n' "$1"; }

{
sec "安装包"
echo "包版本: @@PACK_VERSION@@ (@@ARCH@@)  构建: @@BUILD_DATE@@"
echo "包路径: $ROOT"

sec "系统"
sw_vers 2>&1
echo "uname -m: $(uname -m)   Rosetta 转译: $(sysctl -n sysctl.proc_translated 2>/dev/null || echo 0)   Apple 芯片: $(sysctl -n hw.optional.arm64 2>/dev/null || echo 0)"
echo "shell: $SHELL   bash: $BASH_VERSION"
df -h "$HOME" | tail -n 1

sec "git / 命令行开发者工具"
echo "xcode-select -p: $(xcode-select -p 2>&1)"
command -v git && git --version 2>&1 | head -n 3

sec "镜像与代理环境变量"
for v in PIP_INDEX_URL UV_INDEX_URL UV_DEFAULT_INDEX npm_config_registry UV_PYTHON_INSTALL_MIRROR HTTP_PROXY HTTPS_PROXY ALL_PROXY NO_PROXY http_proxy https_proxy all_proxy HERMES_HOME HERMES_RUNTIME_DIR; do
    eval "val=\"\${$v:-}\""
    [ -z "$val" ] || echo "$v=$val"
done
echo "-- 系统代理（scutil --proxy）"
scutil --proxy 2>/dev/null | grep -E 'Enable|Proxy|Port' | head -n 12
echo "-- 启动文件里的 Hermes 设置"
grep -Hn -E 'Hermes|\.local/bin' "$HOME/.zshrc" "$HOME/.zprofile" "$HOME/.bash_profile" "$HOME/.profile" 2>/dev/null

sec "网络连通（HEAD，10 秒超时）"
for u in https://github.com https://api.github.com https://pypi.org/simple/ https://pypi.tuna.tsinghua.edu.cn/simple/ \
         https://mirrors.aliyun.com/pypi/simple/ https://registry.npmjs.org/ https://registry.npmmirror.com/ \
         https://hermes-assets.nousresearch.com/ https://swcdn.apple.com/; do
    code="$(curl -sS -o /dev/null -I -m 10 -w '%{http_code} %{time_total}s' "$u" 2>&1)"
    echo "$u -> $code"
done

sec "安装目录"
ls -la "$HH" 2>&1 | head -n 30
if [ -d "$ID/.git" ]; then
    echo "-- git: $(git -C "$ID" rev-parse HEAD 2>&1)  $(git -C "$ID" describe --tags 2>&1)"
    git -C "$ID" status --short 2>&1 | head -n 10
fi
ls -la "$HH/tools" 2>&1 | head -n 40
echo "-- launcher"
ls -la "$HOME/.local/bin/hermes" "$ID/.hermes/bin/hermes" 2>&1

sec "config.yaml 的 update 段"
[ -f "$HH/config.yaml" ] && awk '/^update:/{f=1} f&&/^[^ ]/&&!/^update:/{f=0} f' "$HH/config.yaml"

sec ".env 里配置了哪些键（只列名字，不显示值）"
[ -f "$HH/.env" ] && grep -E '^[A-Za-z_][A-Za-z0-9_]*=.' "$HH/.env" | cut -d= -f1

sec "hermes --version / doctor"
H=""
for c in "$HOME/.local/bin/hermes" "$ID/.hermes/bin/hermes"; do [ -x "$c" ] && { H="$c"; break; }; done
if [ -n "$H" ]; then
    "$H" --version 2>&1 | head -n 5
    "$H" doctor 2>&1 | tail -n 60
else
    echo "找不到 hermes 命令"
fi

sec "最近的安装日志（末尾 60 行）"
for f in $(ls -t "$ROOT"/logs/install-*.log 2>/dev/null | head -n 1) "$HH/logs/install.log"; do
    [ -f "$f" ] && { echo "-- $f"; tail -n 60 "$f"; }
done
} > "$OUT" 2>&1

echo "诊断报告已生成：$OUT"
echo "把这个文件发给老师，或让你的 AI 助手读它。报告里没有 API Key 的值。"
