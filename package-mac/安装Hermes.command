#!/bin/bash
# 双击运行。若 macOS 提示「无法验证开发者」：到「系统设置 → 隐私与安全性」底部点「仍要打开」，
# 或改用终端：输入 bash 加空格，把 install-offline.sh 拖进终端，回车。
cd "$(dirname "$0")" || exit 1
/bin/bash ./install-offline.sh "$@"
echo
read -r -p "按回车键关闭窗口..." _
