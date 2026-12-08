# Hermes Agent Windows 离线/国内加速安装包 —— 主脚本
# 用法：双击 Install-Hermes.bat（推荐），或在 PowerShell 里：
#   powershell -NoProfile -ExecutionPolicy Bypass -File .\install-offline.ps1
# 可选参数：
#   -Mirror tuna|aliyun|ustc|none   Python 包镜像（默认 tuna 清华；none = 直连 PyPI）
#   -Online                         不锁定在包内版本，安装时联网查最新稳定版（GitHub 通才用）
#   -SkipBrowser                    不装内置浏览器（Chromium）
#   -SkipComputerUse                不装电脑操控驱动（cua-driver）
#   -NoPersistMirrors               镜像设置只本次生效，不写入用户环境变量
#   -NoSetup                        装完不进入 hermes setup 配置向导
[CmdletBinding()]
param(
    [ValidateSet('tuna', 'aliyun', 'ustc', 'none')][string]$Mirror = 'tuna',
    [switch]$Online,
    [switch]$SkipBrowser,
    [switch]$SkipComputerUse,
    [switch]$NoPersistMirrors,
    [switch]$NoSetup
)

$ErrorActionPreference = 'Stop'
$PackVersion = '@@PACK_VERSION@@'
$PackCommit = '@@PACK_COMMIT@@'
$UvVersion = '@@UV_VERSION@@'
$GitVersion = '@@GIT_VERSION@@'
$PyBuildTag = '@@PY_BUILD@@'

$Root = $PSScriptRoot
$Seed = Join-Path $Root 'seed'
$LogDir = Join-Path $Root 'logs'
New-Item -ItemType Directory -Force -Path $LogDir | Out-Null
$Stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$LogFile = Join-Path $LogDir "install-$Stamp.log"

function Write-Log([string]$msg, [string]$color = 'Cyan') {
    $line = "[{0}] {1}" -f (Get-Date -Format 'HH:mm:ss'), $msg
    Write-Host $line -ForegroundColor $color
    Add-Content -LiteralPath $LogFile -Value $line -Encoding UTF8
}
function Write-Ok([string]$m) { Write-Log "[OK] $m" 'Green' }
function Write-Warn2([string]$m) { Write-Log "[!] $m" 'Yellow' }
function Stop-Install([string]$code, [string]$m) {
    Write-Log "[X] [$code] $m" 'Red'
    Write-Log "安装中止。请把 logs 文件夹里最新的 install-*.log 发给老师，或让你的 AI 助手读 AGENTS.md 排查（错误码 $code）。" 'Red'
    exit 1
}

function Invoke-Exe([scriptblock]$Body) {
    # Windows PowerShell 5.1 + ErrorActionPreference=Stop 会把原生程序的 stderr 当成致命错误，这里临时放宽
    $old = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
    try { & $Body } finally { $ErrorActionPreference = $old }
}

Write-Log "Hermes Agent 离线安装包 $PackVersion  (日志: $LogFile)"

# ---------------------------------------------------------------- 0. 预检
try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12 } catch { }

$os = [Environment]::OSVersion.Version
$build = [int](Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -ErrorAction SilentlyContinue).CurrentBuildNumber
$edition = (Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -ErrorAction SilentlyContinue).ProductName
Write-Log "系统: $edition  版本 $($os)  Build $build  PowerShell $($PSVersionTable.PSVersion)"
if ($os.Major -lt 10 -or $build -lt 17763) {
    Stop-Install 'E01-OS' "需要 Windows 10 1809（Build 17763）或更新版本 / Windows 11 / Windows Server 2019+。Win7/8.1 无法运行 Python 3.14 和 Node 26。"
}
$machineArch = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Environment' -ErrorAction SilentlyContinue).PROCESSOR_ARCHITECTURE
switch ($machineArch) {
    'AMD64' { $Arch = 'x64'; $PyArch = 'x86_64' }
    'ARM64' { $Arch = 'arm64'; $PyArch = 'aarch64' }
    default { Stop-Install 'E02-ARCH' "不支持的 CPU 架构: $machineArch（只支持 64 位 x64 / ARM64，32 位系统装不了）" }
}
$Target = "win32-$Arch"
Write-Log "CPU 架构: $Target"

$HermesHome = if ($env:HERMES_HOME) { $env:HERMES_HOME } else { Join-Path $env:LOCALAPPDATA 'hermes' }
$InstallDir = Join-Path $HermesHome 'hermes-agent'
$Store = if ($env:HERMES_RUNTIME_DIR) { $env:HERMES_RUNTIME_DIR } else { Join-Path $HermesHome 'tools' }
Write-Log "安装位置: $InstallDir"

$drive = Get-PSDrive -Name ($HermesHome.Substring(0, 1)) -ErrorAction SilentlyContinue
if ($drive -and $drive.Free -lt 6GB) {
    Stop-Install 'E03-DISK' ("{0} 盘剩余 {1:N1} GB，至少需要 6 GB。清理磁盘后重试。" -f $drive.Name, ($drive.Free / 1GB))
}
if (-not (Test-Path (Join-Path $Seed 'seed-manifest.json'))) {
    Stop-Install 'E04-PACK' "安装包不完整：找不到 seed\seed-manifest.json。请完整解压整个压缩包（不要在压缩软件里直接双击运行）。"
}
if ($Root.Length -gt 120) { Write-Warn2 "安装包所在路径很长，建议解压到 C:\HermesSetup 这样的短路径" }

# ---------------------------------------------------------------- 1. 校验安装包
Write-Log "校验安装包文件完整性（SHA256）..."
$manifest = Get-Content -Raw -Encoding UTF8 (Join-Path $Seed 'seed-manifest.json') | ConvertFrom-Json
$mine = @($manifest | Where-Object { $_.ok -and ($_.target -eq $Target -or $_.target -eq 'any') })
foreach ($m in $mine) {
    $p = Join-Path $Seed "tools\fetch-$($m.sha256)\$($m.file)"
    if (-not (Test-Path -LiteralPath $p)) { Stop-Install 'E05-SEED' "缺文件 $p，请重新解压完整安装包" }
    $h = (Get-FileHash -LiteralPath $p -Algorithm SHA256).Hash.ToLowerInvariant()
    if ($h -ne $m.sha256) { Stop-Install 'E05-SEED' "文件损坏 $($m.file)（哈希不符）。重新下载安装包。" }
}
Write-Ok ("{0} 个依赖文件校验通过" -f $mine.Count)
function Get-SeedFile([string]$pkg) {
    $m = $mine | Where-Object { $_.package -eq $pkg } | Select-Object -First 1
    if (-not $m) { return $null }
    return Join-Path $Seed "tools\fetch-$($m.sha256)\$($m.file)"
}

# ---------------------------------------------------------------- 2. 国内镜像
$mirrors = @{
    tuna   = 'https://pypi.tuna.tsinghua.edu.cn/simple'
    aliyun = 'https://mirrors.aliyun.com/pypi/simple/'
    ustc   = 'https://mirrors.ustc.edu.cn/pypi/simple'
}
$envSet = [ordered]@{
    npm_config_registry      = 'https://registry.npmmirror.com/'
    UV_HTTP_TIMEOUT          = '300'
    UV_HTTP_RETRIES          = '5'
    UV_CONCURRENT_DOWNLOADS  = '4'
}
if ($Mirror -ne 'none') { $envSet['PIP_INDEX_URL'] = $mirrors[$Mirror] }
foreach ($k in $envSet.Keys) {
    $userVal = [Environment]::GetEnvironmentVariable($k, 'User')
    if ($userVal) { Write-Log "保留你已有的 $k=$userVal"; Set-Item "env:$k" $userVal; continue }
    Set-Item "env:$k" $envSet[$k]
    if (-not $NoPersistMirrors) { [Environment]::SetEnvironmentVariable($k, $envSet[$k], 'User') }
    Write-Log "设置 $k=$($envSet[$k])$(if (-not $NoPersistMirrors) { '（已写入用户环境变量，hermes update 也会用）' })"
}

# ---------------------------------------------------------------- 3. 预置依赖缓存
New-Item -ItemType Directory -Force -Path $Store | Out-Null
Write-Log "预置依赖到 $Store ..."
foreach ($m in $mine) {
    $dst = Join-Path $Store "fetch-$($m.sha256)"
    $dstFile = Join-Path $dst $m.file
    if (Test-Path -LiteralPath $dstFile) { continue }
    if (Test-Path -LiteralPath $dst) { Remove-Item -LiteralPath $dst -Recurse -Force }
    New-Item -ItemType Directory -Force -Path $dst | Out-Null
    Copy-Item -LiteralPath (Join-Path $Seed "tools\fetch-$($m.sha256)\$($m.file)") -Destination $dstFile
    Unblock-File -LiteralPath $dstFile -ErrorAction SilentlyContinue
}
Write-Ok "依赖缓存就位（官方安装器命中缓存就不会再去 GitHub 下载）"

# uv：官方脚本只认 <store>\uv-<ver>-<target>\uv.exe
$uvDir = Join-Path $Store "uv-$UvVersion-$Target"
$uvExe = Join-Path $uvDir 'uv.exe'
if (-not (Test-Path $uvExe)) {
    $zip = Get-SeedFile 'uv'
    $tmp = Join-Path $env:TEMP "hermes-uv-$PID"
    Expand-Archive -LiteralPath $zip -DestinationPath $tmp -Force
    New-Item -ItemType Directory -Force -Path $uvDir | Out-Null
    Get-ChildItem $tmp -Recurse -Include 'uv.exe', 'uvx.exe' | ForEach-Object { Move-Item $_.FullName (Join-Path $uvDir $_.Name) -Force }
    Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
Invoke-Exe { & $uvExe --version } | Out-Null
if ($LASTEXITCODE) { Stop-Install 'E10-UV' "uv.exe 无法运行（多半是杀毒软件拦截，见 AGENTS.md）" }
Write-Ok "uv $UvVersion 就位"

# git：官方脚本只认 <store>\git-<ver>-<target>\cmd\git.exe
$gitDir = Join-Path $Store "git-$GitVersion-$Target"
$gitExe = Join-Path $gitDir 'cmd\git.exe'
if (-not (Test-Path $gitExe)) {
    $sfx = Get-SeedFile 'git'
    $stage = Join-Path $Store ".staging-git-offline-$PID"
    Unblock-File -LiteralPath $sfx -ErrorAction SilentlyContinue
    Write-Log "解压便携版 Git（约 1 分钟）..."
    $p = Start-Process -FilePath $sfx -ArgumentList "-o`"$stage`"", '-y' -PassThru -Wait
    if ($p.ExitCode -or -not (Test-Path (Join-Path $stage 'cmd\git.exe'))) {
        Remove-Item $stage -Recurse -Force -ErrorAction SilentlyContinue
        Stop-Install 'E11-GIT' "便携版 Git 解压失败（退出码 $($p.ExitCode)）：磁盘满 / 路径过长 / 杀毒拦截"
    }
    if (Test-Path $gitDir) { attrib.exe -R "$gitDir\*" /S /D | Out-Null; Remove-Item $gitDir -Recurse -Force }
    [IO.Directory]::Move($stage, $gitDir)
}
$env:Path = "$gitDir\cmd;$gitDir\usr\bin;$env:Path"
Write-Ok "Git $GitVersion 就位"

# 引导用 Python：uv 从「镜像目录」装，镜像目录先指向包内文件，失败再试 npmmirror，最后回落官方
$pyReq = "cpython-3.14-windows-$PyArch-none"
Invoke-Exe { & $uvExe python find --managed-python --no-project $pyReq 2>$null } | Out-Null
if ($LASTEXITCODE) {
    # uv 装的是 python-build-standalone 的 stripped 版（与 PM 用的 install_only 不是同一个文件），包内单独带了一份
    $pyFile = Get-SeedFile 'python-bootstrap'
    $mirrorDir = Join-Path $env:TEMP "hermes-pbs-mirror-$PID"
    $sources = @()
    if ($pyFile) {
        New-Item -ItemType Directory -Force -Path (Join-Path $mirrorDir $PyBuildTag) | Out-Null
        Copy-Item -LiteralPath $pyFile -Destination (Join-Path $mirrorDir "$PyBuildTag\$([IO.Path]::GetFileName($pyFile))")
        $sources += ([Uri](New-Object Uri($mirrorDir))).AbsoluteUri.TrimEnd('/')
    }
    $sources += @('https://registry.npmmirror.com/-/binary/python-build-standalone', '')
    $ok = $false
    foreach ($src in $sources) {
        if ($src) { $env:UV_PYTHON_INSTALL_MIRROR = $src } else { Remove-Item env:UV_PYTHON_INSTALL_MIRROR -ErrorAction SilentlyContinue }
        Write-Log "安装引导 Python 3.14（来源: $(if ($src) { $src } else { '官方 GitHub' })）"
        Invoke-Exe { & $uvExe python install --no-bin --no-registry $pyReq 2>&1 } | ForEach-Object { Add-Content -LiteralPath $LogFile -Value "$_" -Encoding UTF8 }
        if (-not $LASTEXITCODE) { $ok = $true; break }
        Write-Warn2 "这一来源失败，换下一个"
    }
    Remove-Item env:UV_PYTHON_INSTALL_MIRROR -ErrorAction SilentlyContinue
    Remove-Item $mirrorDir -Recurse -Force -ErrorAction SilentlyContinue
    if (-not $ok) { Stop-Install 'E12-PY' "引导 Python 安装失败（三个来源都不通），见日志" }
}
Write-Ok "引导 Python 就位"

# ---------------------------------------------------------------- 4. 源码
if (-not (Test-Path (Join-Path $InstallDir '.git'))) {
    if ((Test-Path $InstallDir) -and (Get-ChildItem -LiteralPath $InstallDir -Force | Select-Object -First 1)) {
        Stop-Install 'E20-DIR' "$InstallDir 已存在且不是 Hermes 目录。把它改名挪走后重试。"
    }
    Write-Log "释放 Hermes Agent $PackVersion 源码..."
    New-Item -ItemType Directory -Force -Path $InstallDir | Out-Null
    Expand-Archive -LiteralPath (Join-Path $Seed 'hermes-agent-git.zip') -DestinationPath $InstallDir -Force
    Invoke-Exe { & $gitExe -C $InstallDir config core.longpaths true }
    Invoke-Exe { & $gitExe -C $InstallDir checkout -q -f --detach $PackVersion 2>&1 } | ForEach-Object { Add-Content -LiteralPath $LogFile -Value "$_" -Encoding UTF8 }
    if ($LASTEXITCODE) { Stop-Install 'E21-SRC' "源码检出失败，见日志" }
    $head = "$(Invoke-Exe { & $gitExe -C $InstallDir rev-parse HEAD })".Trim()
    if ($head -ne $PackCommit) { Stop-Install 'E21-SRC' "源码版本不符：$head" }
    Write-Ok "源码 $PackVersion 就位"
} else {
    Write-Log "检测到已有安装，交给官方安装器修复/升级"
}

# 锁定 stable 通道：官方安装器就不会再联网查「最新版本」（被墙时会卡很久）
$cfg = Join-Path $HermesHome 'config.yaml'
if (-not $Online -and -not (Test-Path $cfg)) {
    $full = (Get-Item -LiteralPath $InstallDir -Force).FullName.TrimEnd('\')
    $sha = [Security.Cryptography.SHA256]::Create().ComputeHash([Text.Encoding]::UTF8.GetBytes($full))
    $id = (-join ($sha | ForEach-Object { $_.ToString('x2') })).Substring(0, 16)
    $example = Join-Path $InstallDir 'cli-config.yaml.example'
    $body = if (Test-Path $example) { [IO.File]::ReadAllText($example) } else { '' }
    if ($body -and -not $body.EndsWith("`n")) { $body += "`n" }
    $body += "`nupdate:`n  installs:`n    ${id}:`n      path: '$($full -replace "'", "''")'`n      channel: stable`n"
    [IO.File]::WriteAllText($cfg, $body, (New-Object Text.UTF8Encoding($false)))
    Write-Ok "已写入 config.yaml（更新通道 = stable）"
}

# ---------------------------------------------------------------- 5. 跑官方安装器
$official = Join-Path $Root 'official\install.ps1'
$args2 = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $official, '-NonInteractive')
if ($SkipBrowser) { $args2 += '-SkipBrowser' }
if ($SkipComputerUse) { $args2 += '-SkipComputerUse' }
Write-Log "运行官方安装器（依赖已预置；Python 包走 $Mirror 镜像，前端包走 npmmirror）。首次约 5-20 分钟..."
$psExe = (Get-Process -Id $PID).Path
Invoke-Exe { & $psExe @args2 2>&1 } | ForEach-Object {
    $s = "$_"
    Write-Host $s
    Add-Content -LiteralPath $LogFile -Value $s -Encoding UTF8
}
$code = $LASTEXITCODE
if ($code) { Stop-Install 'E30-OFFICIAL' "官方安装器失败（退出码 $code）。日志里最后一个 [X] 行就是原因。" }

# ---------------------------------------------------------------- 6. 验证
$bin = Join-Path $HermesHome 'bin'
$hermes = @('hermes.exe', 'hermes.cmd') | ForEach-Object { Join-Path $bin $_ } | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $hermes) { Stop-Install 'E40-VERIFY' "安装器显示成功，但 $bin 下找不到 hermes 命令" }
$env:Path = "$bin;$env:Path"
$ver = (Invoke-Exe { & $hermes --version 2>&1 } | Out-String).Trim()
Write-Ok "安装完成：$ver"
Write-Log "以后打开【新的】PowerShell / 终端窗口，直接输入 hermes 即可使用。"

if (-not $NoSetup) {
    Write-Log "进入配置向导（填模型 API Key）。不想现在配，按 Ctrl+C，以后运行 hermes setup。" 'Green'
    & $hermes setup
}
exit 0
