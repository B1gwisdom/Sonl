# Sonl 源码提交包（D7）
# 用法：powershell -ExecutionPolicy Bypass -File tool\package.ps1
$ErrorActionPreference = 'Stop'

$root = Split-Path -Parent $PSScriptRoot
$stage = Join-Path $root '.package-staging'
$zip = Join-Path $root 'Sonl_src.zip'

Write-Host '[1/5] flutter clean ...'
$flutter = (Get-Command flutter -ErrorAction SilentlyContinue).Source
if (-not $flutter) { $flutter = 'D:\Flutter\bin\flutter.bat' }
Push-Location (Join-Path $root 'app')
& $flutter clean
if ($LASTEXITCODE -ne 0) { throw 'flutter clean failed' }
Pop-Location

Write-Host '[2/5] prepare staging ...'
if (Test-Path -LiteralPath $stage) {
    Remove-Item -LiteralPath $stage -Recurse -Force
}
New-Item -ItemType Directory -Path $stage -Force | Out-Null

$include = @('app', 'server', 'docs', 'README.md', 'LICENSE', '.gitignore')
foreach ($item in $include) {
    $source = Join-Path $root $item
    if (Test-Path -LiteralPath $source) {
        Copy-Item -LiteralPath $source -Destination (Join-Path $stage $item) -Recurse -Force
    } else {
        Write-Warning "missing: $item"
    }
}

Write-Host '[3/5] remove forbidden files ...'
Get-ChildItem -LiteralPath $stage -Recurse -Force -File | Where-Object {
    $_.Name -eq 'key.properties' -or
    $_.Extension -eq '.jks' -or
    $_.Extension -eq '.db' -or
    $_.FullName -match '[\\/](build|\.dart_tool|\.git|memory)[\\/]'
} | Remove-Item -Force

Write-Host '[4/5] compress ...'
if (Test-Path -LiteralPath $zip) {
    Remove-Item -LiteralPath $zip -Force
}
$entries = Get-ChildItem -LiteralPath $stage -Force | ForEach-Object { $_.FullName }
Compress-Archive -Path $entries -DestinationPath $zip -CompressionLevel Optimal

Write-Host '[5/5] cleanup ...'
Remove-Item -LiteralPath $stage -Recurse -Force

Write-Host "Done: $zip"
Write-Host 'Next: extract to a temp folder and verify dart pub get / flutter pub get / flutter analyze.'
