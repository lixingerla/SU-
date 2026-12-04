# =====================================================================
#  SUNetSwitch-Apply.ps1  —— 由计划任务以管理员身份调用，不要直接双击
#  Mode: allow | official | blockall
# =====================================================================
param(
    [Parameter(Mandatory = $true)]
    [ValidateSet('allow', 'official', 'blockall')]
    [string]$Mode
)

$ErrorActionPreference = 'Continue'
$dir        = 'C:\ProgramData\SUNetSwitch'
$logFile    = Join-Path $dir 'apply.log'
$stateFile  = Join-Path $dir 'state.json'
$configFile = Join-Path $dir 'config.json'

function Write-Log([string]$msg) {
    $line = (Get-Date -Format 'yyyy-MM-dd HH:mm:ss') + '  ' + $msg
    try { Add-Content -LiteralPath $logFile -Value $line -Encoding UTF8 -ErrorAction Stop } catch { }
}

Write-Log "===== apply start: $Mode ====="

# ---------------- 1. 防火墙规则（按进程拦截） ----------------
$groupAll = 'SUNetSwitch-All'      # 彻底断网：SketchUp / LayOut / 辅助进程
$groupOff = 'SUNetSwitch-Official' # 只断官方：遥测 / 崩溃上报进程

$groups = @(
    @{ Name = $groupAll; Enable = ($Mode -eq 'blockall') },
    @{ Name = $groupOff; Enable = ($Mode -eq 'official') }
)
foreach ($g in $groups) {
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    $ok = $false

    # 优先用 netsh 按组一次性开关（快），失败再逐条回退
    try {
        $arg = if ($g.Enable) { 'yes' } else { 'no' }
        & netsh.exe advfirewall firewall set rule group="$($g.Name)" new enable=$arg *> $null
        if ($LASTEXITCODE -eq 0) { $ok = $true }
    } catch { }

    if (-not $ok) {
        Write-Log "  netsh 失败，回退逐条设置: $($g.Name)"
        $want = if ($g.Enable) { 'True' } else { 'False' }
        foreach ($r in @(Get-NetFirewallRule -Group $g.Name -ErrorAction SilentlyContinue)) {
            $done = $false
            for ($i = 0; $i -lt 4 -and -not $done; $i++) {
                try { Set-NetFirewallRule -Name $r.Name -Enabled $want -ErrorAction Stop; $done = $true }
                catch { Start-Sleep -Milliseconds 250; $err = $_.Exception.Message }
            }
            if (-not $done) { Write-Log "  [ERR] rule '$($r.DisplayName)': $err" }
        }
    }

    $sw.Stop()
    Write-Log ("  firewall {0}: enable={1} ok={2} took={3}ms" -f $g.Name, $g.Enable, $ok, $sw.ElapsedMilliseconds)
}

# ---------------- 2. hosts 域名拦截 ----------------
$hostsPath = Join-Path $env:SystemRoot 'System32\drivers\etc\hosts'
$markBegin = '# >>> SUNetSwitch BEGIN (do not edit)'
$markEnd   = '# <<< SUNetSwitch END'

try {
    $backup = Join-Path $dir 'hosts.original.txt'
    if (-not (Test-Path -LiteralPath $backup)) {
        Copy-Item -LiteralPath $hostsPath -Destination $backup -Force -ErrorAction Stop
    }

    # 读取（带重试；读不到就放弃本次写入，绝不允许把文件写空）
    $raw = $null
    $lastErr = ''
    for ($i = 0; $i -lt 6; $i++) {
        try { $raw = [System.IO.File]::ReadAllText($hostsPath); break }
        catch { $lastErr = $_.Exception.Message; Start-Sleep -Milliseconds 350 }
    }
    if ($null -eq $raw) { throw "读取 hosts 失败：$lastErr" }
    if ($raw.Length -eq 0 -and (Get-Item -LiteralPath $hostsPath).Length -gt 0) {
        throw '读取 hosts 得到空内容，已中止写入以防损坏'
    }

    # 剥离已有拦截段：只删除本工具插入的那一个前导换行，其余内容逐字节保留
    function Strip-SUBlock([string]$txt) {
        $i = $txt.IndexOf($markBegin)
        if ($i -lt 0) { return $txt }
        $j = $txt.IndexOf($markEnd, $i)
        if ($j -lt 0) { return $txt }
        $end = $j + $markEnd.Length
        while ($end -lt $txt.Length -and $txt[$end] -ne "`n") { $end++ }
        if ($end -lt $txt.Length) { $end++ }
        $start = $i
        if ($start -ge 2 -and $txt[$start - 1] -eq "`n" -and $txt[$start - 2] -eq "`r") { $start -= 2 }
        elseif ($start -ge 1 -and $txt[$start - 1] -eq "`n") { $start -= 1 }
        return $txt.Substring(0, $start) + $txt.Substring($end)
    }

    $text = Strip-SUBlock $raw
    if ($Mode -eq 'official') {
        $cfg = Get-Content -LiteralPath $configFile -Raw -Encoding UTF8 | ConvertFrom-Json
        if ($text.Length -gt 0) { $text += "`r`n" }
        $text += $markBegin + "`r`n"
        foreach ($d in $cfg.domains) { $text += "0.0.0.0 $d`r`n" }
        $text += $markEnd + "`r`n"
        Write-Log ("  hosts: blocked {0} domains" -f $cfg.domains.Count)
    } else {
        Write-Log '  hosts: block section removed'
    }

    # 写入 hosts：带重试，避开杀软/系统占用
    $written = $false
    for ($i = 0; $i -lt 8 -and -not $written; $i++) {
        try {
            [System.IO.File]::WriteAllText($hostsPath, $text, [System.Text.Encoding]::ASCII)
            $written = $true
        } catch {
            $lastErr = $_.Exception.Message
            Start-Sleep -Milliseconds 350
        }
    }
    if (-not $written) { throw "写入 hosts 失败（重试 8 次）：$lastErr" }
    & ipconfig.exe /flushdns *> $null
} catch {
    Write-Log "  [ERR] hosts: $($_.Exception.Message)"
}

# ---------------- 3. 记录状态 ----------------
try {
    $state = [ordered]@{
        mode = $Mode
        time = (Get-Date).ToString('yyyy-MM-dd HH:mm:ss')
    }
    ($state | ConvertTo-Json) | Set-Content -LiteralPath $stateFile -Encoding UTF8 -Force -ErrorAction Stop
    Write-Log "  state written: $Mode"
} catch {
    Write-Log "  [ERR] state: $($_.Exception.Message)"
}

Write-Log "===== apply done: $Mode ====="
