# =====================================================================
#  SUNetSwitch-Watch.ps1 —— 常驻守护：SU/LO 启动时自动确保处于断网状态
#  由计划任务 SUNetSwitch-Watch 在登录时以管理员身份拉起，不要手动双击
# =====================================================================
$ErrorActionPreference = 'Continue'
$dir       = 'C:\ProgramData\SUNetSwitch'
$log       = Join-Path $dir 'watch.log'
$stateFile = Join-Path $dir 'state.json'
$applyPs   = Join-Path $dir 'SUNetSwitch-Apply.ps1'

# 单实例互斥，防止重复拉起
$script:mtx = New-Object System.Threading.Mutex($false, 'Global\SUNetSwitchWatch')
if (-not $script:mtx.WaitOne(0)) { exit }

function WLog([string]$m) {
    try {
        Add-Content -LiteralPath $log -Value ((Get-Date -Format 'yyyy-MM-dd HH:mm:ss') + '  ' + $m) -Encoding UTF8
    } catch { }
}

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

        # 清理已退出的 pid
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
