# 在本机导出 Windows 版（Godot 版本见 tools/godot-version.txt，需要对应导出模板）。
# 用法：
#   $env:GODOT_BIN = "D:\Godot\Godot_v4.7.2-stable_win64_console.exe"
#   powershell -File tools\export_windows.ps1
# 首次会下载官方导出模板到 Godot 的数据目录并校验 SHA256；-SkipDownload 表示已装好模板、只导出。

param(
    [switch]$SkipDownload
)

$ErrorActionPreference = "Stop"

$root = Split-Path -Parent $PSScriptRoot
$godot = $env:GODOT_BIN
if (-not $godot) {
    throw "请先设置 GODOT_BIN，例如 `$env:GODOT_BIN = 'D:\Godot\Godot_v4.7.2-stable_win64_console.exe'"
}
if (-not (Test-Path $godot)) {
    throw "GODOT_BIN 指向的文件不存在：$godot"
}

$versionFile = Join-Path $PSScriptRoot "godot-version.txt"
if (-not (Test-Path $versionFile)) {
    throw "找不到版本文件：$versionFile"
}
$version = (Get-Content -Raw $versionFile).Trim()
if (-not $version) {
    throw "版本文件为空：$versionFile"
}

$sumsFile = Join-Path $PSScriptRoot "godot-sha256.txt"
function Get-ExpectedSha256([string]$name) {
    $line = Get-Content $sumsFile | Where-Object {
        $_ -notmatch '^\s*#' -and (($_ -split '\s+')[1]) -eq $name
    } | Select-Object -First 1
    if (-not $line) {
        throw "tools\godot-sha256.txt 缺少 $name 的校验和（版本与 godot-version.txt 不一致？）"
    }
    return (($line -split '\s+')[0]).ToLower()
}

function Assert-FileSha256([string]$path, [string]$name) {
    $expected = Get-ExpectedSha256 $name
    $actual = (Get-FileHash -Algorithm SHA256 -LiteralPath $path).Hash.ToLower()
    if ($actual -ne $expected) {
        throw "$name 校验失败：期望 $expected，实际 $actual"
    }
    Write-Host "SHA256 校验通过：$name"
}

$templateVersion = $version -replace '-stable$', '.stable'
$templateDir = if ($env:APPDATA) {
    Join-Path $env:APPDATA "Godot\export_templates\$templateVersion"
} else {
    Join-Path $HOME ".local/share/godot/export_templates/$templateVersion"
}
$templateExe = Join-Path $templateDir "windows_release_x86_64.exe"

if (-not (Test-Path $templateExe)) {
    if ($SkipDownload) {
        throw "未找到导出模板：$templateExe（去掉 -SkipDownload 让脚本自动下载）"
    }
    $tmp = Join-Path $root "_backup\tpl"
    New-Item -ItemType Directory -Force $tmp | Out-Null
    $tpz = Join-Path $tmp "Godot_v${version}_export_templates.tpz"
    if (-not (Test-Path $tpz)) {
        $url = "https://github.com/godotengine/godot-builds/releases/download/$version/Godot_v${version}_export_templates.tpz"
        Write-Host "下载导出模板（约 1GB）：$url"
        if (Get-Command gh -ErrorAction SilentlyContinue) {
            gh release download $version --repo godotengine/godot-builds `
                --pattern "Godot_v${version}_export_templates.tpz" --dir $tmp --clobber
        } else {
            Invoke-WebRequest -Uri $url -OutFile $tpz
        }
    }
    Assert-FileSha256 $tpz "Godot_v${version}_export_templates.tpz"
    # Expand-Archive 只认 .zip 扩展名，先把官方 .tpz 复制成 .zip 再解压
    $tpzZip = Join-Path $tmp "Godot_v${version}_export_templates.zip"
    Copy-Item -LiteralPath $tpz -Destination $tpzZip -Force
    $extract = Join-Path $tmp "extract"
    if (Test-Path $extract) { Remove-Item $extract -Recurse -Force }
    Expand-Archive -Path $tpzZip -DestinationPath $extract -Force
    Remove-Item -LiteralPath $tpzZip -Force
    New-Item -ItemType Directory -Force $templateDir | Out-Null
    Copy-Item (Join-Path $extract "templates\*") $templateDir -Recurse -Force
}

Write-Host "导出到 game\build\windows\salvation.exe"
New-Item -ItemType Directory -Force (Join-Path $root "game\build\windows") | Out-Null
& $godot --headless --path (Join-Path $root "game") `
    --export-release "Windows Desktop" "build/windows/salvation.exe"
if ($LASTEXITCODE -ne 0) {
    throw "导出失败，退出码 $LASTEXITCODE"
}
Write-Host "完成：$root\game\build\windows\salvation.exe"
