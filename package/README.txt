Hermes Agent Windows 安装包（国内加速版） @@PACK_VERSION@@
================================================

【三步装好】
1. 把整个压缩包解压到一个短路径，比如 C:\HermesSetup
   （不要在压缩软件里直接双击运行；路径里最好不要有中文）
2. 双击 Install-Hermes.bat
   - 如果弹出蓝色 "Windows 已保护你的电脑"：点 "更多信息" -> "仍要运行"
   - 杀毒软件（360/火绒等）弹窗：选择 "允许" / "信任"
3. 等它跑完（约 5-20 分钟），最后会进入配置向导，按提示填模型 API Key。
   装完后打开一个【新的】终端窗口，输入 hermes 即可使用。

【电脑要求】
- Windows 10（1809 及以上）/ Windows 11，64 位；普通电脑和 ARM 骁龙本都可以
- 家庭版/专业版/企业版都行，未激活也行，不需要管理员权限
- C 盘至少 6 GB 空间
- 需要能上网（不用翻墙）：大文件已经打包好了，Python 包和前端包会自动走清华 / npmmirror 国内镜像

【装不上怎么办】
1. 双击 Diagnose-Hermes.bat，会在 logs 文件夹生成 diagnose-xxxx.txt
2. 把 logs 文件夹里最新的 install-xxxx.log 和 diagnose-xxxx.txt 发给老师
3. 或者：如果你在用 Claude Code / Codex 等 AI 助手，直接对它说
   "读一下这个文件夹里的 AGENTS.md，帮我把 Hermes 装好"
   它会按里面的排障手册自动排查。

【常见情况】
- 输入 hermes 提示找不到：关掉所有终端窗口，重新打开再试
- 中文显示乱码：不影响安装，看 logs 里的日志文件即可
- 不需要浏览器/电脑操控功能、或杀毒一直拦：
  在本文件夹打开 PowerShell 运行
  powershell -ExecutionPolicy Bypass -File .\install-offline.ps1 -SkipBrowser -SkipComputerUse

【文件说明】
Install-Hermes.bat    双击安装
Diagnose-Hermes.bat   双击生成诊断报告（只读，不改动电脑，不收集 API Key）
AGENTS.md             给 AI 助手看的排障手册
install-offline.ps1   安装主脚本
official\install.ps1  官方原版安装脚本（未修改）
seed\                 预先下载好的依赖（源码、Git、Python、Node、Chromium 等，已做 SHA256 校验）
