# =====================================================================
#  SUNetSwitch-Watch.ps1 —— 常驻守护：SU/LO 启动时自动确保处于断网状态
#  由计划任务 SUNetSwitch-Watch 以 SYSTEM / 开机自启方式拉起，请勿手动双击
# =====================================================================
$ErrorActionPreference = 'Continue'
$dir       = 'C:\ProgramData\SUNetSwitch'
$log       = Join-Path $dir 'watch.log'
$stateFile = Join-Path $dir 'state.json'
$applyPs   = Join-Path $dir 'SUNetSwitch-Apply.ps1'

function WLog([string]$m) {
    try {
        Add-Content -LiteralPath $log -Value ((Get-Date -Format 'yyyy-MM-dd HH:mm:ss') + '  ' + $m) -Encoding UTF8
    } catch { }
}

# ---- 单实例互斥 ----
# 注意：若上一个实例被强制结束，互斥体会处于 "abandoned" 状态，
# WaitOne 会抛 AbandonedMutexException。此时应视为已获得所有权继续运行，
# 否则守护会静默退出、再也不会被拉起。
$script:mtx = New-Object System.Threading.Mutex($false, 'Global\SUNetSwitchWatch')
$acquired = $false
try {
    $acquired = $script:mtx.WaitOne(0)
} catch [System.Threading.AbandonedMutexException] {
    $acquired = $true
    WLog 'recovered abandoned mutex (previous instance was killed)'
} catch {
    $acquired = $true
    WLog "mutex check failed, continuing: $($_.Exception.Message)"
}
if (-not $acquired) { exit }

WLog "watcher started (pid=$PID)"

$seen = @{}

while ($true) {
    try {
        $procs = @(Get-Process -Name 'SketchUp', 'LayOut' -ErrorAction SilentlyContinue)
        foreach ($p in $procs) {
            if ($seen.ContainsKey($p.Id)) { continue }
            $seen[$p.Id] = $true

            $mode = 'unknown'
            try {
                $mode = (Get-Content -LiteralPath $stateFile -Raw -Encoding UTF8 | ConvertFrom-Json).mode
            } catch { }

            if ($mode -eq 'allow' -or $mode -eq 'unknown') {
                WLog "detected $($p.ProcessName).exe (pid=$($p.Id)), current mode=$mode -> switch to official"
                try {
                    & $applyPs -Mode 'official'
                    WLog "-> applied official OK"
                } catch {
                    WLog "-> apply FAILED: $($_.Exception.Message)"
                }
            } else {
                WLog "detected $($p.ProcessName).exe (pid=$($p.Id)), mode=$mode -> keep"
            }
        }

        # 清理已退出的 pid，避免字典无限增长
        if ($seen.Count -gt 0) {
            foreach ($k in @($seen.Keys)) {
                if (-not (Get-Process -Id $k -ErrorAction SilentlyContinue)) { $seen.Remove($k) }
            }
        }
    } catch {
        WLog "loop error: $($_.Exception.Message)"
    }

    Start-Sleep -Seconds 1
}
