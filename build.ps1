# =====================================================================
#  build.ps1 —— 生成发布用的 zip（自动排除 .git 等开发文件）
#  用法：右键"使用 PowerShell 运行"，或在仓库根目录执行 ./build.ps1
# =====================================================================
$ErrorActionPreference = 'Stop'

$root  = $PSScriptRoot
$name  = Split-Path $root -Leaf
$out   = Join-Path (Split-Path $root -Parent) "$name.zip"
$stage = Join-Path $env:TEMP ('sunetswitch_build_' + [guid]::NewGuid().ToString('N').Substring(0, 8))

New-Item -ItemType Directory -Path (Join-Path $stage $name) -Force | Out-Null

Get-ChildItem -LiteralPath $root -Recurse -File |
    Where-Object { $_.FullName -notmatch '\\\.git\\' -and $_.Extension -ne '.zip' } |
    ForEach-Object {
        $rel = $_.FullName.Substring($root.Length).TrimStart('\')
        $dst = Join-Path (Join-Path $stage $name) $rel
        New-Item -ItemType Directory -Path (Split-Path $dst) -Force | Out-Null
        Copy-Item -LiteralPath $_.FullName -Destination $dst -Force
    }

if (Test-Path -LiteralPath $out) { Remove-Item -LiteralPath $out -Force }
Compress-Archive -Path (Join-Path $stage $name) -DestinationPath $out -CompressionLevel Optimal
Remove-Item -LiteralPath $stage -Recurse -Force

$size = [math]::Round((Get-Item -LiteralPath $out).Length / 1KB, 1)
Write-Host "已生成: $out  ($size KB)" -ForegroundColor Green
