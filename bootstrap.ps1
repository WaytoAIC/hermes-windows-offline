# Hermes Agent Windows 一键安装入口（给人和 Agent 用）
# 自动：判断系统和 CPU 架构 → 从 Release 下载对应安装包（GitHub 直连，慢就换国内加速镜像，
# 一律用 GitHub API 给的 SHA256 校验）→ 解压 → 运行包内 install-offline.ps1。
#
# 用法（PowerShell）：
#   powershell -NoProfile -ExecutionPolicy Bypass -File .\bootstrap.ps1            # 人：装完进配置向导
#   powershell -NoProfile -ExecutionPolicy Bypass -File .\bootstrap.ps1 -NoSetup   # Agent：不进交互向导
#   ... -ZipPath D:\下载\Hermes-Windows-x64-v0.23.6.zip                              # 已从网盘等渠道下好压缩包
# 参数：
#   -Tag latest|offline-vX.Y.Z   用哪个 Release（默认最新）
#   -Dest C:\HermesSetup         解压位置
#   -ZipPath <路径>              跳过下载，直接用本地压缩包
#   -Sha256 <hex>                配合 -ZipPath 校验
#   -Proxies <前缀,...>          GitHub 加速镜像前缀，默认 gh-proxy.com / ghproxy.net / ghfast.top
#   其余参数（-Mirror -NoSetup -SkipBrowser -SkipComputerUse -Online -NoPersistMirrors）原样传给 install-offline.ps1
[CmdletBinding()]
param(
    [string]$Tag = 'latest',
    [string]$Dest = 'C:\HermesSetup',
    [string]$ZipPath = '',
    [string]$Sha256 = '',
    [string[]]$Proxies = @('https://gh-proxy.com/', 'https://ghproxy.net/', 'https://ghfast.top/'),
    [ValidateSet('tuna', 'aliyun', 'ustc', 'none')][string]$Mirror = 'tuna',
    [switch]$NoSetup,
    [switch]$SkipBrowser,
    [switch]$SkipComputerUse,
    [switch]$Online,
    [switch]$NoPersistMirrors
)

$ErrorActionPreference = 'Stop'
$Repo = 'WaytoAIC/hermes-windows-offline'
function Say([string]$m, [string]$c = 'Cyan') { Write-Host "[bootstrap] $m" -ForegroundColor $c }
function Die([string]$code, [string]$m) {
    Say "[X] [$code] $m" 'Red'
    Say "排障：读安装包里的 AGENTS.md，或仓库 https://github.com/$Repo 的 AGENTS.md" 'Red'
    exit 1
}
try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12 } catch { }

# ---- 1. 系统与架构
$nt = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -ErrorAction SilentlyContinue
$build = [int]$nt.CurrentBuildNumber
if ([Environment]::OSVersion.Version.Major -lt 10 -or $build -lt 17763) {
    Die 'B01-OS' "需要 Windows 10 1809+ / Windows 11 / Server 2019+，当前 Build $build"
}
$machineArch = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Environment').PROCESSOR_ARCHITECTURE
$Arch = switch ($machineArch) { 'AMD64' { 'x64' } 'ARM64' { 'arm64' } default { $null } }
if (-not $Arch) { Die 'B02-ARCH' "不支持的 CPU 架构 $machineArch（需要 64 位 x64 或 ARM64）" }
Say "系统 $($nt.ProductName) Build $build，架构 $Arch"

$curl = Join-Path $env:SystemRoot 'System32\curl.exe'
function Get-Hash([string]$p) { (Get-FileHash -LiteralPath $p -Algorithm SHA256).Hash.ToLowerInvariant() }

# ---- 2. 拿到安装包
if ($ZipPath) {
    if (-not (Test-Path -LiteralPath $ZipPath)) { Die 'B10-ZIP' "找不到 $ZipPath" }
    $zip = (Resolve-Path -LiteralPath $ZipPath).Path
    if ($Sha256) {
        if ((Get-Hash $zip) -ne $Sha256.ToLowerInvariant()) { Die 'B11-HASH' "压缩包 SHA256 不符，文件损坏或被篡改" }
        Say "压缩包 SHA256 校验通过" 'Green'
    } else {
        Say "[!] 未提供 -Sha256，跳过整包校验（包内依赖仍会逐个校验）" 'Yellow'
    }
} else {
    $api = if ($Tag -eq 'latest') { "https://api.github.com/repos/$Repo/releases/latest" } else { "https://api.github.com/repos/$Repo/releases/tags/$Tag" }
    Say "查询 Release：$api"
    $hdr = @{ 'User-Agent' = 'hermes-offline-bootstrap'; Accept = 'application/vnd.github+json' }
    if ($env:GITHUB_TOKEN) { $hdr['Authorization'] = "Bearer $env:GITHUB_TOKEN" }
    $rel = $null
    try { $rel = Invoke-RestMethod -Uri $api -Headers $hdr -TimeoutSec 30 } catch { Say "[!] GitHub API 不可用（$($_.Exception.Message)），改从 github.com 获取版本信息" 'Yellow' }
    if ($rel) {
        $asset = $rel.assets | Where-Object { $_.name -like "Hermes-Windows-$Arch-*.zip" } | Select-Object -First 1
        if (-not $asset) { Die 'B21-ASSET' "Release $($rel.tag_name) 里没有 $Arch 安装包" }
        $relTag = $rel.tag_name; $assetName = $asset.name; $assetUrl = $asset.browser_download_url; $assetSize = [int64]$asset.size
        $want = "$($asset.digest)" -replace '^sha256:', ''
    } else {
        # API 不通或被限流（教室共用出口 IP 时常见 403）：从 github.com 的 latest 跳转拿版本号，按命名规则拼出文件名
        $relTag = $Tag
        if ($Tag -eq 'latest') {
            $relTag = ''
            $loc = (& $curl -fsSI --connect-timeout 15 -m 30 "https://github.com/$Repo/releases/latest" 2>$null) | Where-Object { $_ -match '^[Ll]ocation:' } | Select-Object -Last 1
            if ($loc -match '/releases/tag/([^/\s]+)') { $relTag = $Matches[1] }
        }
        if ($relTag -notmatch '^offline-v\d+\.\d+\.\d+$') { Die 'B20-API' "连不上 GitHub。请从网盘等渠道下载 Hermes-Windows-$Arch-*.zip，再用 -ZipPath 运行本脚本" }
        $assetName = "Hermes-Windows-$Arch-$($relTag -replace '^offline-', '').zip"
        $assetUrl = "https://github.com/$Repo/releases/download/$relTag/$assetName"
        $assetSize = [int64]0; $want = ''
    }
    if ($want -notmatch '^[0-9a-f]{64}$') {
        # 校验值只从 github.com 本站取（不走加速镜像），镜像下载的文件必须与它一致
        $shaText = (& $curl -fsSL --connect-timeout 15 -m 30 "$assetUrl.sha256" 2>$null) | Out-String
        $want = (($shaText.Trim() -split '\s+')[0]).ToLowerInvariant()
    }
    if ($want -notmatch '^[0-9a-f]{64}$') { Die 'B22-DIGEST' "拿不到官方 SHA256，出于安全不下载（镜像无法校验）" }
    if ($assetSize -gt 0) { Say ("Release {0}：{1}（{2:N0} MB）" -f $relTag, $assetName, ($assetSize / 1MB)) } else { Say "Release ${relTag}：$assetName" }

    $dlDir = Join-Path $env:USERPROFILE 'Downloads'
    if (-not (Test-Path $dlDir)) { $dlDir = $env:TEMP }
    $zip = Join-Path $dlDir $assetName
    if ((Test-Path -LiteralPath $zip) -and (Get-Hash $zip) -eq $want) {
        Say "已有完整的下载文件，跳过下载" 'Green'
    } else {
        $direct = $assetUrl
        $sources = @($direct) + @($Proxies | Where-Object { $_ } | ForEach-Object { $_.TrimEnd('/') + '/' + $direct })
        $ok = $false
        foreach ($src in $sources) {
            Say "下载：$src"
            # 直连给 5 分钟试速度；不行就换镜像（-C - 断点续传，换源不丢已下部分）
            $limit = if ($src -eq $direct) { '300' } else { '3600' }
            $old = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
            & $curl -L -C - --fail --retry 3 --retry-delay 5 --connect-timeout 20 -m $limit -o $zip $src
            $ErrorActionPreference = $old
            if ((Test-Path -LiteralPath $zip) -and (Get-Hash $zip) -eq $want) { $ok = $true; break }
            $size = if (Test-Path -LiteralPath $zip) { (Get-Item -LiteralPath $zip).Length } else { 0 }
            if ($assetSize -gt 0 -and $size -ge $assetSize) { Remove-Item -LiteralPath $zip -Force }   # 完整但哈希不对 = 坏/被篡改，丢掉
            Say "[!] 这个来源没完成，换下一个" 'Yellow'
        }
        if (-not $ok) { Die 'B23-DOWNLOAD' "所有来源都下载失败。请手动下载后用 -ZipPath 运行" }
        Say "下载完成，SHA256 校验通过" 'Green'
    }
}

# ---- 3. 解压
$name = [IO.Path]::GetFileNameWithoutExtension($zip)
$pkg = Join-Path $Dest $name
if (-not (Test-Path (Join-Path $pkg 'install-offline.ps1'))) {
    Say "解压到 $Dest ..."
    New-Item -ItemType Directory -Force -Path $Dest | Out-Null
    try { Expand-Archive -LiteralPath $zip -DestinationPath $Dest -Force } catch { Die 'B30-UNZIP' "解压失败：$($_.Exception.Message)（磁盘空间 / 杀毒拦截）" }
}
if (-not (Test-Path (Join-Path $pkg 'install-offline.ps1'))) { Die 'B30-UNZIP' "解压后找不到 $pkg\install-offline.ps1" }
Get-ChildItem -LiteralPath $pkg -Recurse -File | Unblock-File -ErrorAction SilentlyContinue

# ---- 4. 安装
$pass = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', (Join-Path $pkg 'install-offline.ps1'), '-Mirror', $Mirror)
foreach ($s in 'NoSetup', 'SkipBrowser', 'SkipComputerUse', 'Online', 'NoPersistMirrors') {
    if ((Get-Variable -Name $s -ValueOnly).IsPresent) { $pass += "-$s" }
}
Say "运行安装器：$pkg\install-offline.ps1"
$ps = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
$old = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
& $ps @pass
$code = $LASTEXITCODE
$ErrorActionPreference = $old
if ($code) { Die 'B40-INSTALL' "安装器失败（退出码 $code）。日志：$pkg\logs\install-*.log；诊断：运行 $pkg\Diagnose-Hermes.bat" }
Say "全部完成。打开新的终端窗口输入 hermes 即可使用。" 'Green'
exit 0
