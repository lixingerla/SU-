# =====================================================================
#  SUNetSwitch-Setup.ps1  —— 一次性安装（需管理员，会自动提权）
#  作用：部署到 C:\ProgramData\SUNetSwitch，创建防火墙规则与免 UAC 计划任务
# =====================================================================
param([switch]$NoPause)

$ErrorActionPreference = 'Stop'
$ConfirmPreference = 'None'

# ---- 自提权 ----
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    $exe = (Get-Process -Id $PID).Path
    if (-not $exe) { $exe = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" }
    $argList = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"")
    if ($NoPause) { $argList += '-NoPause' }
    Start-Process -FilePath $exe -Verb RunAs -ArgumentList $argList
    exit
}

$src  = $PSScriptRoot
$dest = 'C:\ProgramData\SUNetSwitch'
Write-Host "===== SUNetSwitch 安装 =====" -ForegroundColor Cyan
Write-Host "源目录: $src"
Write-Host "目标目录: $dest"

New-Item -ItemType Directory -Path $dest -Force | Out-Null
Start-Transcript -Path (Join-Path $dest 'install.log') -Force | Out-Null
Copy-Item -LiteralPath (Join-Path $src 'SUNetSwitch-Apply.ps1') -Destination $dest -Force
Copy-Item -LiteralPath (Join-Path $src 'SUNetSwitch-GUI.ps1')   -Destination $dest -Force
Copy-Item -LiteralPath (Join-Path $src 'SUNetSwitch-Watch.ps1') -Destination $dest -Force

# 图标资源（与 src 同级的 assets 目录）
$pkgRoot = Split-Path $src -Parent
foreach ($res in @('icon.ico', 'icon.png')) {
    $from = Join-Path $pkgRoot "assets\$res"
    if (Test-Path -LiteralPath $from) { Copy-Item -LiteralPath $from -Destination $dest -Force }
}

# ---- 定位 SketchUp 安装根目录 ----
$root = $null
$uninst = @(
    'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
    'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*'
)
$entry = Get-ItemProperty $uninst -ErrorAction SilentlyContinue |
         Where-Object { $_.DisplayName -like 'SketchUp*' -and $_.InstallLocation } |
         Select-Object -First 1
if ($entry) { $root = $entry.InstallLocation.TrimEnd('\') }
if (-not $root) {
    foreach ($c in @('C:\Program Files\SketchUp', 'C:\Program Files (x86)\SketchUp', 'D:\SketchUp', 'E:\SketchUp')) {
        if (Test-Path (Join-Path $c 'SketchUp\SketchUp.exe')) { $root = $c; break }
    }
}
if (-not $root) {
    Write-Host '未在注册表中找到 SketchUp 安装路径。' -ForegroundColor Yellow
    $root = Read-Host '请输入 SketchUp 安装根目录（其下应有 SketchUp\SketchUp.exe）'
    if (-not (Test-Path (Join-Path $root 'SketchUp\SketchUp.exe'))) { throw "路径无效：$root" }
}
Write-Host "SketchUp 安装根目录: $root"

# ---- 收集目标进程 ----
$allCandidates = @(
    "$root\SketchUp\SketchUp.exe",
    "$root\SketchUp\sketchup_webhelper.exe",
    "$root\SketchUp\sketchup_metadata_extractor.exe",
    "$root\SketchUp\BsSndRpt64.exe",
    "$root\LayOut\LayOut.exe",
    "$root\LayOut\sketchup_webhelper.exe",
    "$root\LayOut\BsSndRpt.exe",
    "$root\LayOut\BsSndRpt64.exe"
)
$allExe = @($allCandidates | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -Unique)

$offCandidates = @(
    "$root\SketchUp\sketchup_metadata_extractor.exe",
    "$root\SketchUp\BsSndRpt64.exe",
    "$root\LayOut\BsSndRpt.exe",
    "$root\LayOut\BsSndRpt64.exe"
)
$offExe = @($offCandidates | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -Unique)

Write-Host ("目标进程：完全断网 {0} 个 / 只断官方 {1} 个" -f $allExe.Count, $offExe.Count)

# ---- 官方域名清单 ----
$domains = @(
    'sketchup.com', 'www.sketchup.com', 'extensions.sketchup.com', '3dwarehouse.sketchup.com',
    'warehouse.sketchup.com', 'licenses.sketchup.com', 'license.sketchup.com', 'auth.sketchup.com',
    'login.sketchup.com', 'identity.sketchup.com', 'accounts.sketchup.com', 'api.sketchup.com',
    'app.sketchup.com', 'my.sketchup.com', 'static.sketchup.com', 'cdn.sketchup.com',
    'download.sketchup.com', 'downloads.sketchup.com', 'services.sketchup.com', 'online.sketchup.com',
    'telemetry.sketchup.com', 'metrics.sketchup.com', 'help.sketchup.com', 'forums.sketchup.com',
    'trimble.com', 'www.trimble.com', 'identity.trimble.com', 'login.trimble.com', 'accounts.trimble.com',
    'api.trimble.com', 'id.trimble.com', 'auth.trimble.com', 'trimbleidentity.com', 'www.trimbleidentity.com',
    'trimblepaas.com', 'api.trimblepaas.com', '3dwarehouse.com', 'www.3dwarehouse.com',
    'sketchup3d.com', 'www.sketchup3d.com'
)

# ---- 写配置 ----
$cfg = [ordered]@{
    installRoot  = $root
    blockAllExe  = $allExe
    officialExe  = $offExe
    domains      = $domains
    updated      = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss')
}
($cfg | ConvertTo-Json -Depth 5) | Set-Content -LiteralPath (Join-Path $dest 'config.json') -Encoding UTF8 -Force

# ---- 清理旧规则并新建 ----
foreach ($g in @('SUNetSwitch-All', 'SUNetSwitch-Official')) {
    Get-NetFirewallRule -Group $g -ErrorAction SilentlyContinue |
        Remove-NetFirewallRule -Confirm:$false -ErrorAction SilentlyContinue
}
$ruleErrors = @()
foreach ($exe in $allExe) {
    $rel  = $exe.Substring($root.Length).TrimStart('\')
    $safe = ($rel -replace '[\\/:*?"<>|]', '-')
    try {
        New-NetFirewallRule -Name "SUNetSwitch-All-$safe" -DisplayName "SUNetSwitch 完全断网 - $safe" -Group 'SUNetSwitch-All' `
            -Direction Outbound -Program $exe -Action Block -Profile Any -Enabled False `
            -Description 'SketchUp/LayOut 断网开关（完全断网模式）' -ErrorAction Stop | Out-Null
    } catch { $ruleErrors += "$rel : $($_.Exception.Message)" }
}
foreach ($exe in $offExe) {
    $rel  = $exe.Substring($root.Length).TrimStart('\')
    $safe = ($rel -replace '[\\/:*?"<>|]', '-')
    try {
        New-NetFirewallRule -Name "SUNetSwitch-Off-$safe" -DisplayName "SUNetSwitch 仅官方 - $safe" -Group 'SUNetSwitch-Official' `
            -Direction Outbound -Program $exe -Action Block -Profile Any -Enabled False `
            -Description 'SketchUp/LayOut 断网开关（只断官方模式）' -ErrorAction Stop | Out-Null
    } catch { $ruleErrors += "$rel : $($_.Exception.Message)" }
}
$cntAll = @(Get-NetFirewallRule -Group 'SUNetSwitch-All'      -ErrorAction SilentlyContinue).Count
$cntOff = @(Get-NetFirewallRule -Group 'SUNetSwitch-Official' -ErrorAction SilentlyContinue).Count
Write-Host "防火墙规则：完全断网组 $cntAll 条，只断官方组 $cntOff 条" -ForegroundColor Green
if ($ruleErrors.Count -gt 0) {
    Write-Host "!! 部分规则创建失败（可能被安全软件拦截）：" -ForegroundColor Yellow
    $ruleErrors | ForEach-Object { Write-Host "   $_" -ForegroundColor Yellow }
}

# ---- 清理历史版本留下的计划任务 ----
foreach ($k in @('Allow', 'Official', 'BlockAll')) {
    $tn = "SUNetSwitch-$k"
    if (Get-ScheduledTask -TaskName $tn -ErrorAction SilentlyContinue) {
        Unregister-ScheduledTask -TaskName $tn -Confirm:$false -ErrorAction SilentlyContinue
        Write-Host "已移除旧计划任务: $tn"
    }
}

# ---- 启动器（保留一个 VBS 备用） ----
$vbs = @'
Set sh = CreateObject("WScript.Shell")
sh.Run "powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File ""C:\ProgramData\SUNetSwitch\SUNetSwitch-GUI.ps1""", 0, False
'@
Set-Content -LiteralPath (Join-Path $dest 'SUNetSwitch.vbs') -Value $vbs -Encoding ASCII -Force

# ---- 桌面快捷方式（直接调 powershell，由脚本自提权） ----
$desktop = [Environment]::GetFolderPath('Desktop')
$lnkPath = Join-Path $desktop 'SU网络开关.lnk'
$wsh = New-Object -ComObject WScript.Shell
$lnk = $wsh.CreateShortcut($lnkPath)
$lnk.TargetPath       = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
$lnk.Arguments        = "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$dest\SUNetSwitch-GUI.ps1`""
$lnk.WorkingDirectory = $dest
$lnk.Description      = 'SketchUp / LayOut 网络开关'
$iconInstalled = Join-Path $dest 'icon.ico'
if (Test-Path -LiteralPath $iconInstalled) {
    $lnk.IconLocation = "$iconInstalled,0"
} elseif (Test-Path "$root\SketchUp\SketchUp.exe") {
    $lnk.IconLocation = "$root\SketchUp\SketchUp.exe,0"
}
$lnk.Save()
Write-Host "桌面快捷方式: $lnkPath" -ForegroundColor Green

# ---- 常驻守护：SU / LO 启动时自动切到断网 ----
$watchPs = Join-Path $dest 'SUNetSwitch-Watch.ps1'
$psExe   = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
$wAct  = New-ScheduledTaskAction -Execute $psExe -Argument "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$watchPs`""
$wTrg  = New-ScheduledTaskTrigger -AtStartup
$wPrin = New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest
$wSet  = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries `
            -ExecutionTimeLimit ([TimeSpan]::Zero) -MultipleInstances IgnoreNew `
            -RestartCount 999 -RestartInterval (New-TimeSpan -Minutes 1) -StartWhenAvailable
Register-ScheduledTask -TaskName 'SUNetSwitch-Watch' -Action $wAct -Trigger $wTrg -Principal $wPrin -Settings $wSet -Force | Out-Null
Enable-ScheduledTask -TaskName 'SUNetSwitch-Watch' | Out-Null
Stop-ScheduledTask   -TaskName 'SUNetSwitch-Watch' -ErrorAction SilentlyContinue
Start-Sleep -Milliseconds 800
Start-ScheduledTask  -TaskName 'SUNetSwitch-Watch'
Write-Host "常驻守护已注册并启动: SUNetSwitch-Watch (SYSTEM / 开机自启)" -ForegroundColor Green

# ---- 初始化状态：断网（仅拦官方域名，模兔云不受影响） ----
& (Join-Path $dest 'SUNetSwitch-Apply.ps1') -Mode 'official'
Write-Host "初始状态已设为：断网（只拦官方服务，模兔云可正常使用）" -ForegroundColor Green

Write-Host ""
Write-Host "===== 安装完成 =====" -ForegroundColor Cyan
Write-Host "桌面双击『SU网络开关』即可切换三种模式。"
Write-Host "配置文件：$dest\config.json（可增删域名/进程，改完重新运行本安装脚本生效）"

if (-not $NoPause) {
    Write-Host ""
    Read-Host "按回车退出"
}
Stop-Transcript | Out-Null
