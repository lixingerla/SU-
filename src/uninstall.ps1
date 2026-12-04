# =====================================================================
#  SU NetSwitch 卸载脚本
# =====================================================================
$ErrorActionPreference = 'Continue'
$ConfirmPreference = 'None'

$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    Start-Process -FilePath (Get-Process -Id $PID).Path -Verb RunAs `
        -ArgumentList '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`""
    exit
}

$dest = 'C:\ProgramData\SUNetSwitch'
Write-Host '=== 卸载 SU NetSwitch ===' -ForegroundColor Cyan

# 1. 计划任务
Write-Host '[1/5] 移除计划任务...'
Stop-ScheduledTask -TaskName 'SUNetSwitch-Watch' -ErrorAction SilentlyContinue
Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue |
    Where-Object { $_.CommandLine -like '*SUNetSwitch-Watch*' } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
Unregister-ScheduledTask -TaskName 'SUNetSwitch-Watch' -Confirm:$false -ErrorAction SilentlyContinue

# 2. 防火墙规则
Write-Host '[2/5] 移除防火墙规则...'
Get-NetFirewallRule -Group 'SUNetSwitch-All', 'SUNetSwitch-Official' -ErrorAction SilentlyContinue |
    Remove-NetFirewallRule -Confirm:$false -ErrorAction SilentlyContinue

# 3. hosts 拦截段
Write-Host '[3/5] 还原 hosts...'
$hostsPath = Join-Path $env:SystemRoot 'System32\drivers\etc\hosts'
$markBegin = '# >>> SUNetSwitch BEGIN (do not edit)'
$markEnd   = '# <<< SUNetSwitch END'
try {
    # 按原始文本剥离拦截段，保证其余内容逐字节不变
    $txt = [System.IO.File]::ReadAllText($hostsPath)
    $i = $txt.IndexOf($markBegin)
    if ($i -ge 0) {
        $j = $txt.IndexOf($markEnd, $i)
        if ($j -ge 0) {
            $end = $j + $markEnd.Length
            while ($end -lt $txt.Length -and $txt[$end] -ne "`n") { $end++ }
            if ($end -lt $txt.Length) { $end++ }
            $start = $i
            if ($start -ge 2 -and $txt[$start - 1] -eq "`n" -and $txt[$start - 2] -eq "`r") { $start -= 2 }
            elseif ($start -ge 1 -and $txt[$start - 1] -eq "`n") { $start -= 1 }
            $txt = $txt.Substring(0, $start) + $txt.Substring($end)
        }
    }
    [System.IO.File]::WriteAllText($hostsPath, $txt, [System.Text.Encoding]::ASCII)
    & ipconfig.exe /flushdns *> $null
    Write-Host '      完成'
} catch { Write-Host "      失败：$($_.Exception.Message)" -ForegroundColor Yellow }

# 4. 程序目录
Write-Host '[4/5] 删除程序目录...'
if (Test-Path $dest) {
    Remove-Item -LiteralPath $dest -Recurse -Force -ErrorAction SilentlyContinue
    if (Test-Path $dest) { Write-Host "      部分文件未删除，请手动删除 $dest" -ForegroundColor Yellow }
}

# 5. 快捷方式
Write-Host '[5/5] 删除桌面快捷方式...'
$lnk = Join-Path ([Environment]::GetFolderPath('Desktop')) 'SU网络开关.lnk'
if (Test-Path $lnk) { Remove-Item -LiteralPath $lnk -Force -ErrorAction SilentlyContinue }

Write-Host ''
Write-Host '=== 卸载完成 ===' -ForegroundColor Green
