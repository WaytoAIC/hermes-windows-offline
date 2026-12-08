# Hermes 安装诊断：只读，不改任何东西。输出 logs\diagnose-<时间>.txt
# 给 AI 助手 / 老师看。不收集 API Key（.env 只列出变量名，不列值）。
$ErrorActionPreference = 'Continue'
$Root = $PSScriptRoot
New-Item -ItemType Directory -Force -Path (Join-Path $Root 'logs') | Out-Null
$Out = Join-Path $Root ("logs\diagnose-{0}.txt" -f (Get-Date -Format 'yyyyMMdd-HHmmss'))
$sb = New-Object System.Text.StringBuilder
function Sec([string]$t) { [void]$sb.AppendLine(""); [void]$sb.AppendLine("==== $t ====") }
function Line([string]$t) { [void]$sb.AppendLine($t) }
function Try-Run([string]$label, [scriptblock]$b) {
    Sec $label
    try { Line ((& $b 2>&1 | Out-String).TrimEnd()) } catch { Line "ERROR: $($_.Exception.Message)" }
}

$HermesHome = if ($env:HERMES_HOME) { $env:HERMES_HOME } else { Join-Path $env:LOCALAPPDATA 'hermes' }
$InstallDir = Join-Path $HermesHome 'hermes-agent'
$Store = if ($env:HERMES_RUNTIME_DIR) { $env:HERMES_RUNTIME_DIR } else { Join-Path $HermesHome 'tools' }

Sec 'SYSTEM'
$nt = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
Line "Product: $($nt.ProductName)  EditionID: $($nt.EditionID)  DisplayVersion: $($nt.DisplayVersion)  Build: $($nt.CurrentBuildNumber).$($nt.UBR)"
Line "Arch(machine): $((Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Environment').PROCESSOR_ARCHITECTURE)  Arch(process): $env:PROCESSOR_ARCHITECTURE"
Line "PowerShell: $($PSVersionTable.PSVersion)  Edition: $($PSVersionTable.PSEdition)"
Line "User: $env:USERNAME  Profile: $env:USERPROFILE  LOCALAPPDATA: $env:LOCALAPPDATA  TEMP: $env:TEMP"
Line "Culture: $((Get-Culture).Name)  ANSI CodePage: $([Text.Encoding]::Default.CodePage)"
Line "IsAdmin: $(([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator))"
Line "LongPathsEnabled: $((Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\FileSystem' -ErrorAction SilentlyContinue).LongPathsEnabled)"
Line "PackageDir: $Root"
Try-Run 'EXECUTION POLICY' { Get-ExecutionPolicy -List | Format-Table -AutoSize }
Try-Run 'DISK' { Get-PSDrive -PSProvider FileSystem | Select-Object Name, @{n='FreeGB';e={[math]::Round($_.Free/1GB,1)}}, @{n='UsedGB';e={[math]::Round($_.Used/1GB,1)}} | Format-Table -AutoSize }

Sec 'ENV (mirror / proxy related)'
foreach ($k in 'HERMES_HOME','HERMES_RUNTIME_DIR','HERMES_REPO_URL','HERMES_INSTALL_CHANNEL','PIP_INDEX_URL','UV_INDEX_URL','UV_DEFAULT_INDEX','UV_PYTHON_INSTALL_MIRROR','UV_HTTP_TIMEOUT','UV_NATIVE_TLS','npm_config_registry','HTTP_PROXY','HTTPS_PROXY','ALL_PROXY','NO_PROXY','SSL_CERT_FILE','REQUESTS_CA_BUNDLE') {
    $p = [Environment]::GetEnvironmentVariable($k, 'Process'); $u = [Environment]::GetEnvironmentVariable($k, 'User'); $m = [Environment]::GetEnvironmentVariable($k, 'Machine')
    if ($p -or $u -or $m) { Line "$k  process=$p  user=$u  machine=$m" }
}
Try-Run 'WINHTTP PROXY' { netsh winhttp show proxy }
$ie = Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings' -ErrorAction SilentlyContinue
Line "IE/System proxy: enabled=$($ie.ProxyEnable) server=$($ie.ProxyServer) autoconfig=$($ie.AutoConfigURL)"

Sec 'SECURITY SOFTWARE'
try { Get-CimInstance -Namespace root/SecurityCenter2 -ClassName AntiVirusProduct | ForEach-Object { Line "AV: $($_.displayName)" } } catch { Line "AV query failed (Server SKU?)" }
foreach ($p in '360Tray','360sd','HipsTray','HipsDaemon','QQPCTray','kxetray','ZhuDongFangYu') { if (Get-Process -Name $p -ErrorAction SilentlyContinue) { Line "Running: $p" } }

Sec 'CONNECTIVITY (HEAD, 10s)'
try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12 } catch { }
foreach ($u in 'https://github.com','https://api.github.com','https://objects.githubusercontent.com','https://hermes-assets.nousresearch.com','https://pypi.org/simple/','https://files.pythonhosted.org','https://pypi.tuna.tsinghua.edu.cn/simple/','https://mirrors.aliyun.com/pypi/simple/','https://registry.npmjs.org','https://registry.npmmirror.com','https://cdn.playwright.dev') {
    $sw = [Diagnostics.Stopwatch]::StartNew()
    try { $r = Invoke-WebRequest -Uri $u -Method Head -TimeoutSec 10 -UseBasicParsing -ErrorAction Stop; Line ("OK   {0,-45} {1} {2}ms" -f $u, $r.StatusCode, $sw.ElapsedMilliseconds) }
    catch { $c = $_.Exception.Response.StatusCode.value__; if ($c) { Line ("OK?  {0,-45} HTTP {1} {2}ms" -f $u, $c, $sw.ElapsedMilliseconds) } else { Line ("FAIL {0,-45} {1}" -f $u, $_.Exception.Message) } }
}

Sec 'INSTALL LAYOUT'
Line "HermesHome: $HermesHome  exists=$(Test-Path $HermesHome)"
Line "InstallDir: $InstallDir  exists=$(Test-Path $InstallDir)  .git=$(Test-Path (Join-Path $InstallDir '.git'))"
Line "Store: $Store"
if (Test-Path $Store) { Get-ChildItem $Store -Force | ForEach-Object { Line "  $($_.Name)" } }
Line "bin: $(if (Test-Path (Join-Path $HermesHome 'bin')) { (Get-ChildItem (Join-Path $HermesHome 'bin') | ForEach-Object Name) -join ', ' } else { 'missing' })"
Line "User PATH contains hermes\bin: $([bool](([Environment]::GetEnvironmentVariable('Path','User')) -like '*hermes\bin*'))"
$gitExe = Get-ChildItem $Store -Directory -Filter 'git-*' -ErrorAction SilentlyContinue | ForEach-Object { Join-Path $_.FullName 'cmd\git.exe' } | Where-Object { Test-Path $_ } | Select-Object -First 1
if ($gitExe -and (Test-Path (Join-Path $InstallDir '.git'))) {
    Try-Run 'GIT STATE' { & $gitExe -C $InstallDir describe --tags --always; & $gitExe -C $InstallDir status --short --branch | Select-Object -First 15; & $gitExe -C $InstallDir remote -v }
}
$cfg = Join-Path $HermesHome 'config.yaml'
if (Test-Path $cfg) { Sec 'config.yaml update/installs block'; $on = $false; foreach ($l in Get-Content $cfg) { if ($l -match '^update:') { $on = $true } elseif ($l -match '^\S') { $on = $false }; if ($on) { Line $l } } }
$envf = Join-Path $HermesHome '.env'
if (Test-Path $envf) { Sec '.env (names only, values hidden)'; Get-Content $envf | Where-Object { $_ -match '^\s*[A-Za-z_][A-Za-z0-9_]*\s*=\s*\S' } | ForEach-Object { Line (($_ -split '=')[0].Trim() + '=***') } }

$official = Join-Path $Root 'official\install.ps1'
if (Test-Path $official) { Try-Run 'OFFICIAL -ShowResolvedPaths' { powershell -NoProfile -ExecutionPolicy Bypass -File $official -ShowResolvedPaths } }

$bin = Join-Path $HermesHome 'bin'
$hermes = @('hermes.exe','hermes.cmd') | ForEach-Object { Join-Path $bin $_ } | Where-Object { Test-Path $_ } | Select-Object -First 1
if ($hermes) {
    Try-Run 'hermes --version' { & $hermes --version }
    Try-Run 'hermes doctor' { & $hermes doctor }
}

Sec 'RECENT LOGS (tail 80 each)'
$logs = @()
$logs += Get-ChildItem (Join-Path $Root 'logs') -Filter 'install-*.log' -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 1
$logs += Get-ChildItem (Join-Path $HermesHome 'logs') -File -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 3
foreach ($f in $logs) { Line "--- $($f.FullName)"; Get-Content $f.FullName -Tail 80 -ErrorAction SilentlyContinue | ForEach-Object { Line $_ } }

[IO.File]::WriteAllText($Out, $sb.ToString(), (New-Object Text.UTF8Encoding($true)))
Write-Host "诊断报告已生成: $Out" -ForegroundColor Green
Write-Host "把这个文件发给老师，或让你的 AI 助手读它 + AGENTS.md。"
