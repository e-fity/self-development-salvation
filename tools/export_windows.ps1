# 在本机导出 Windows 版（需要 Godot 4.7.2 与导出模板）。
# 用法：
#   $env:GODOT_BIN = "D:\Godot\Godot_v4.7.2-stable_win64_console.exe"
#   powershell -File tools\export_windows.ps1
# 首次会下载约 1GB 的官方导出模板到 Godot 的数据目录；-SkipDownload 表示已装好模板、只导出。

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

$version = "4.7.2-stable"
$templateDir = if ($env:APPDATA) {
    Join-Path $env:APPDATA "Godot\export_templates\4.7.2.stable"
} else {
    Join-Path $HOME ".local/share/godot/export_templates/4.7.2.stable"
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
    $extract = Join-Path $tmp "extract"
    if (Test-Path $extract) { Remove-Item $extract -Recurse -Force }
    Expand-Archive -Path $tpz -DestinationPath $extract -Force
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
