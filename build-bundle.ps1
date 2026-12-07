[CmdletBinding()]
param()

$ErrorActionPreference = "Stop"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$RootDir = $PSScriptRoot
$BinDir = Join-Path $RootDir "bin"
New-Item -ItemType Directory -Force -Path $BinDir | Out-Null

function Download-FileSafe {
    param([string]$Url, [string]$DestPath, [string]$Label)
    Write-Host ("  Mengunduh {0}..." -f $Label) -ForegroundColor Cyan
    $curl = Get-Command "curl.exe" -ErrorAction SilentlyContinue
    if ($curl) {
        & $curl.Source -fL --retry 3 --progress-bar $Url -o $DestPath
        if ($LASTEXITCODE -eq 0 -and (Test-Path $DestPath)) { return }
    }
    Invoke-WebRequest -Uri $Url -OutFile $DestPath -UseBasicParsing
}

Write-Host "Menyiapkan paket offline di: $BinDir" -ForegroundColor Yellow

# 1. Official standalone yt-dlp.exe (does not depend on Python)
$ytDlpDest = Join-Path $BinDir "yt-dlp.exe"
Download-FileSafe -Url "https://github.com/yt-dlp/yt-dlp/releases/latest/download/yt-dlp.exe" -DestPath $ytDlpDest -Label "yt-dlp.exe (standalone)"

# 2. ffmpeg.exe & ffprobe.exe (reuse from PATH if available, else download)
$ffDest = Join-Path $BinDir "ffmpeg.exe"
$fpDest = Join-Path $BinDir "ffprobe.exe"
$sysFf = Get-Command "ffmpeg.exe" -ErrorAction SilentlyContinue
$sysFp = Get-Command "ffprobe.exe" -ErrorAction SilentlyContinue

if ($sysFf -and $sysFp) {
    Copy-Item -Path $sysFf.Source -Destination $ffDest -Force
    Copy-Item -Path $sysFp.Source -Destination $fpDest -Force
    Write-Host ("  [OK] Menyalin ffmpeg & ffprobe dari {0}" -f (Split-Path $sysFf.Source -Parent)) -ForegroundColor Green
} else {
    $ffZip = Join-Path $env:TEMP "ytbundle_ffmpeg.zip"
    $ffExt = Join-Path $env:TEMP "ytbundle_ffmpeg_ext"
    try {
        if (Test-Path $ffExt) { Remove-Item -Path $ffExt -Recurse -Force }
        Download-FileSafe -Url "https://www.gyan.dev/ffmpeg/builds/ffmpeg-release-essentials.zip" -DestPath $ffZip -Label "FFmpeg Essentials"
        Expand-Archive -Path $ffZip -DestinationPath $ffExt -Force
        Copy-Item -Path (Get-ChildItem -Path $ffExt -Filter "ffmpeg.exe" -Recurse | Select-Object -First 1).FullName -Destination $ffDest -Force
        Copy-Item -Path (Get-ChildItem -Path $ffExt -Filter "ffprobe.exe" -Recurse | Select-Object -First 1).FullName -Destination $fpDest -Force
    } finally {
        if (Test-Path $ffZip) { Remove-Item $ffZip -Force -ErrorAction SilentlyContinue }
        if (Test-Path $ffExt) { Remove-Item $ffExt -Recurse -Force -ErrorAction SilentlyContinue }
    }
}

# 3. deno.exe
$denoDest = Join-Path $BinDir "deno.exe"
$sysDeno = Get-Command "deno.exe" -ErrorAction SilentlyContinue
if ($sysDeno) {
    Copy-Item -Path $sysDeno.Source -Destination $denoDest -Force
    Write-Host "  [OK] Menyalin deno.exe dari sistem" -ForegroundColor Green
} else {
    $denoZip = Join-Path $env:TEMP "ytbundle_deno.zip"
    $denoExt = Join-Path $env:TEMP "ytbundle_deno_ext"
    try {
        if (Test-Path $denoExt) { Remove-Item -Path $denoExt -Recurse -Force }
        Download-FileSafe -Url "https://github.com/denoland/deno/releases/latest/download/deno-x86_64-pc-windows-msvc.zip" -DestPath $denoZip -Label "Deno JS Runtime"
        Expand-Archive -Path $denoZip -DestinationPath $denoExt -Force
        Copy-Item -Path (Get-ChildItem -Path $denoExt -Filter "deno.exe" -Recurse | Select-Object -First 1).FullName -Destination $denoDest -Force
    } finally {
        if (Test-Path $denoZip) { Remove-Item $denoZip -Force -ErrorAction SilentlyContinue }
        if (Test-Path $denoExt) { Remove-Item $denoExt -Recurse -Force -ErrorAction SilentlyContinue }
    }
}

Write-Host ""
Write-Host "[SELESAI] Folder siap di-ZIP dan dikirim ke teman!" -ForegroundColor Green
Write-Host "Teman cukup ekstrak lalu klik 2x Install.bat." -ForegroundColor Cyan
