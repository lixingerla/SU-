# =====================================================================
#  SUNetSwitch-GUI.ps1  —— SketchUp / LayOut 网络开关界面
#  需要管理员权限（启动时自动提权一次），切换模式即时生效
# =====================================================================
$ErrorActionPreference = 'Continue'

# ---- 自提权 ----
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    $ps = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
    try {
        Start-Process -FilePath $ps -Verb RunAs -ArgumentList '-NoProfile', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden', '-File', "`"$PSCommandPath`""
    } catch { }
    exit
}

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

$dirname   = 'C:\ProgramData\SUNetSwitch'
$stateFile = Join-Path $dirname 'state.json'
$applyPs   = Join-Path $dirname 'SUNetSwitch-Apply.ps1'
$configFile = Join-Path $dirname 'config.json'

if (-not (Test-Path -LiteralPath $applyPs)) {
    [System.Windows.Forms.MessageBox]::Show("安装文件缺失，请先以管理员身份运行 SUNetSwitch-Setup.ps1。", "SU 网络开关") | Out-Null
    exit
}

$script:ModeName = @{
    'allow'    = '允许联网'
    'official' = '断网（保留模兔云）'
    'blockall' = '彻底断网'
}

function Get-CurrentMode {
    try {
        $s = Get-Content -LiteralPath $stateFile -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json
        if ($s.mode) { return [string]$s.mode }
    } catch { }
    return 'unknown'
}

# ---------------- 界面 ----------------
$form = New-Object System.Windows.Forms.Form
$form.Text = 'SketchUp / LayOut 网络开关'
$form.Size = New-Object System.Drawing.Size(470, 402)
$form.StartPosition = 'CenterScreen'
$form.FormBorderStyle = 'FixedDialog'
$form.MaximizeBox = $false
$form.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 9)
$form.BackColor = [System.Drawing.Color]::FromArgb(250, 250, 252)

# 窗口图标
$icoFile = Join-Path $dirname 'icon.ico'
if (Test-Path -LiteralPath $icoFile) {
    try { $form.Icon = New-Object System.Drawing.Icon($icoFile) } catch { }
}

$title = New-Object System.Windows.Forms.Label
$title.Text = '控制 SketchUp 与 LayOut 的网络'
$title.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 12, [System.Drawing.FontStyle]::Bold)
$title.Location = New-Object System.Drawing.Point(18, 14)
$title.Size = New-Object System.Drawing.Size(420, 28)
$form.Controls.Add($title)

$sub = New-Object System.Windows.Forms.Label
$sub.Text = '只作用于 SketchUp / LayOut，其他软件不受影响。已建立的连接需重启程序才完全断开。'
$sub.ForeColor = [System.Drawing.Color]::DimGray
$sub.Location = New-Object System.Drawing.Point(20, 42)
$sub.Size = New-Object System.Drawing.Size(420, 20)
$form.Controls.Add($sub)

$rbAllow = New-Object System.Windows.Forms.RadioButton
$rbAllow.Text = '允许联网 — 不做任何拦截'
$rbAllow.Location = New-Object System.Drawing.Point(22, 74)
$rbAllow.Size = New-Object System.Drawing.Size(410, 24)
$form.Controls.Add($rbAllow)

$rbOfficial = New-Object System.Windows.Forms.RadioButton
$rbOfficial.Text = '断网（推荐·默认）— 拦 Trimble/SketchUp 官方，模兔云照常'
$rbOfficial.Location = New-Object System.Drawing.Point(22, 102)
$rbOfficial.Size = New-Object System.Drawing.Size(410, 24)
$form.Controls.Add($rbOfficial)

$rbBlock = New-Object System.Windows.Forms.RadioButton
$rbBlock.Text = '彻底断网 — 按进程全断，模兔云插件云端功能会失效'
$rbBlock.Location = New-Object System.Drawing.Point(22, 130)
$rbBlock.Size = New-Object System.Drawing.Size(410, 24)
$form.Controls.Add($rbBlock)

$lblWarn = New-Object System.Windows.Forms.Label
$lblWarn.Text = '注意：“只断官方服务”会拦截订阅登录所需域名，若 SketchUp 提示需要重新登录，切回放行即可。'
$lblWarn.ForeColor = [System.Drawing.Color]::FromArgb(170, 90, 0)
$lblWarn.Location = New-Object System.Drawing.Point(22, 160)
$lblWarn.Size = New-Object System.Drawing.Size(420, 36)
$form.Controls.Add($lblWarn)

$lblStatus = New-Object System.Windows.Forms.Label
$lblStatus.Location = New-Object System.Drawing.Point(22, 204)
$lblStatus.Size = New-Object System.Drawing.Size(420, 26)
$lblStatus.Font = New-Object System.Drawing.Font('Microsoft YaHei UI', 10, [System.Drawing.FontStyle]::Bold)
$form.Controls.Add($lblStatus)

$btnApply = New-Object System.Windows.Forms.Button
$btnApply.Text = '应用'
$btnApply.Location = New-Object System.Drawing.Point(22, 244)
$btnApply.Size = New-Object System.Drawing.Size(150, 44)
$btnApply.BackColor = [System.Drawing.Color]::FromArgb(0, 120, 212)
$btnApply.ForeColor = [System.Drawing.Color]::White
$btnApply.FlatStyle = 'Flat'
$form.Controls.Add($btnApply)

$btnFolder = New-Object System.Windows.Forms.Button
$btnFolder.Text = '打开配置文件夹'
$btnFolder.Location = New-Object System.Drawing.Point(186, 244)
$btnFolder.Size = New-Object System.Drawing.Size(130, 44)
$btnFolder.FlatStyle = 'Flat'
$form.Controls.Add($btnFolder)

$btnClose = New-Object System.Windows.Forms.Button
$btnClose.Text = '关闭'
$btnClose.Location = New-Object System.Drawing.Point(330, 244)
$btnClose.Size = New-Object System.Drawing.Size(100, 44)
$btnClose.FlatStyle = 'Flat'
$form.Controls.Add($btnClose)

$chkAuto = New-Object System.Windows.Forms.CheckBox
$chkAuto.Text = '启动 SketchUp / LayOut 时自动检查并切到断网'
$chkAuto.Location = New-Object System.Drawing.Point(22, 296)
$chkAuto.Size = New-Object System.Drawing.Size(420, 24)
$form.Controls.Add($chkAuto)

$lblLog = New-Object System.Windows.Forms.Label
$lblLog.Text = "状态文件：$stateFile"
$lblLog.Location = New-Object System.Drawing.Point(22, 324)
$lblLog.Size = New-Object System.Drawing.Size(410, 18)
$lblLog.ForeColor = [System.Drawing.Color]::Gray
$form.Controls.Add($lblLog)

$lblTime = New-Object System.Windows.Forms.Label
$lblTime.Location = New-Object System.Drawing.Point(22, 342)
$lblTime.Size = New-Object System.Drawing.Size(410, 18)
$lblTime.ForeColor = [System.Drawing.Color]::Gray
$form.Controls.Add($lblTime)

# ---------------- 逻辑 ----------------
function Refresh-UI {
    $m = Get-CurrentMode
    $n = $script:ModeName[$m]
    if (-not $n) { $n = "未知（$m）" }
    $lblStatus.Text = "当前模式：$n"
    switch ($m) {
        'allow'    { $lblStatus.ForeColor = [System.Drawing.Color]::FromArgb(0, 130, 60);   $rbAllow.Checked = $true }
        'official' { $lblStatus.ForeColor = [System.Drawing.Color]::FromArgb(180, 110, 0);  $rbOfficial.Checked = $true }
        'blockall' { $lblStatus.ForeColor = [System.Drawing.Color]::FromArgb(190, 30, 30);  $rbBlock.Checked = $true }
        default    { $lblStatus.ForeColor = [System.Drawing.Color]::Gray; $rbAllow.Checked = $true }
    }
    try {
        $s = Get-Content -LiteralPath $stateFile -Raw -Encoding UTF8 | ConvertFrom-Json
        $lblTime.Text = "上次切换：$($s.time)"
    } catch { $lblTime.Text = '' }
}

$btnApply.Add_Click({
    $mode = if ($rbAllow.Checked) { 'allow' } elseif ($rbOfficial.Checked) { 'official' } else { 'blockall' }
    $btnApply.Enabled = $false
    $lblStatus.Text = '正在应用…'
    $form.Refresh()
    try {
        & $applyPs -Mode $mode
        Start-Sleep -Milliseconds 300
    } catch {
        [System.Windows.Forms.MessageBox]::Show("应用失败：`n$($_.Exception.Message)`n`n请查看日志：$dirname\apply.log", '错误', 'OK', 'Error') | Out-Null
    }
    Refresh-UI
    $btnApply.Enabled = $true
})

$btnFolder.Add_Click({ Start-Process explorer.exe $dirname })
$btnClose.Add_Click({ $form.Close() })

# ---------------- 自动守护开关 ----------------
$script:uiReady = $false
function Get-WatchEnabled {
    try {
        $t = Get-ScheduledTask -TaskName 'SUNetSwitch-Watch' -ErrorAction Stop
        return ("$($t.State)" -ne 'Disabled')
    } catch { return $false }
}

$chkAuto.Checked = Get-WatchEnabled

$chkAuto.Add_CheckedChanged({
    if (-not $script:uiReady) { return }
    try {
        if ($chkAuto.Checked) {
            Enable-ScheduledTask  -TaskName 'SUNetSwitch-Watch' -ErrorAction Stop | Out-Null
            Start-ScheduledTask   -TaskName 'SUNetSwitch-Watch' -ErrorAction Stop
        } else {
            Stop-ScheduledTask    -TaskName 'SUNetSwitch-Watch' -ErrorAction SilentlyContinue
            Disable-ScheduledTask -TaskName 'SUNetSwitch-Watch' -ErrorAction Stop | Out-Null
        }
    } catch {
        [System.Windows.Forms.MessageBox]::Show("自动守护设置失败：`n$($_.Exception.Message)", '提示', 'OK', 'Warning') | Out-Null
    }
})
$script:uiReady = $true

Refresh-UI
[void]$form.ShowDialog()
