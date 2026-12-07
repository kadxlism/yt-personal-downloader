[CmdletBinding()]
param(
    [switch]$NoLaunchPrompt,
    [switch]$CreateDesktopShortcut = $true
)

$ErrorActionPreference = "Stop"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$SourceRoot = $PSScriptRoot
$AppName = "YT Downloader"
$AppVersion = "1.0.0"
$InstallDir = Join-Path $env:LOCALAPPDATA "YTDownloader"
$InstallBinDir = Join-Path $InstallDir "bin"
$LocalBundleBin = Join-Path $SourceRoot "bin"
$StartMenuRoot = [Environment]::GetFolderPath("Programs")
$StartMenuShortcut = Join-Path $StartMenuRoot "YT Downloader.lnk"
$DesktopShortcut = Join-Path ([Environment]::GetFolderPath("Desktop")) "YT Downloader.lnk"
$RegUninstallPath = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\YTDownloader"

function Download-FileSafe {
    param(
        [string]$Url,
        [string]$DestPath,
        [string]$Label
    )
    Write-Host ("  Mengunduh {0}..." -f $Label) -ForegroundColor Cyan
    $curl = Get-Command "curl.exe" -ErrorAction SilentlyContinue
    if ($curl) {
        & $curl.Source -fL --retry 3 --progress-bar $Url -o $DestPath
        if ($LASTEXITCODE -eq 0 -and (Test-Path $DestPath)) {
            return
        }
    }
    Invoke-WebRequest -Uri $Url -OutFile $DestPath -UseBasicParsing
}

function New-AppShortcut {
    param(
        [string]$ShortcutPath,
        [string]$TargetPath,
        [string]$Arguments,
        [string]$WorkingDir,
        [string]$IconPath,
        [string]$Description
    )
    $wsh = New-Object -ComObject WScript.Shell
    $sc = $wsh.CreateShortcut($ShortcutPath)
    $sc.TargetPath = $TargetPath
    $sc.Arguments = $Arguments
    $sc.WorkingDirectory = $WorkingDir
    $sc.IconLocation = "$IconPath,0"
    $sc.Description = $Description
    $sc.Save()
}

Clear-Host
Write-Host "+======================================================================+" -ForegroundColor Red
Write-Host "|                   INSTALASI YT DOWNLOADER v$AppVersion                     |" -ForegroundColor White
Write-Host "+======================================================================+" -ForegroundColor Red
Write-Host ""
Write-Host ("Lokasi instalasi : {0}" -f $InstallDir) -ForegroundColor Gray
Write-Host ""

# 1. Prepare directories and copy app files
Write-Host "[1/4] Menyalin file aplikasi..." -ForegroundColor Yellow
New-Item -ItemType Directory -Force -Path $InstallDir | Out-Null
New-Item -ItemType Directory -Force -Path $InstallBinDir | Out-Null

$srcAppScript = Join-Path $SourceRoot "app\ytdownloader.ps1"
$srcAppIcon = Join-Path $SourceRoot "app\aralevytdlp.ico"
$srcUninstallPs1 = Join-Path $SourceRoot "uninstall.ps1"
$srcUninstallBat = Join-Path $SourceRoot "Uninstall.bat"

if (-not (Test-Path $srcAppScript)) {
    throw "File aplikasi tidak ditemukan: $srcAppScript"
}

Copy-Item -Path $srcAppScript -Destination (Join-Path $InstallDir "ytdownloader.ps1") -Force
if (Test-Path $srcAppIcon) {
    Copy-Item -Path $srcAppIcon -Destination (Join-Path $InstallDir "aralevytdlp.ico") -Force
}
if (Test-Path $srcUninstallPs1) {
    Copy-Item -Path $srcUninstallPs1 -Destination (Join-Path $InstallDir "uninstall.ps1") -Force
}
if (Test-Path $srcUninstallBat) {
    Copy-Item -Path $srcUninstallBat -Destination (Join-Path $InstallDir "Uninstall.bat") -Force
}

# 2. Provision yt-dlp, ffmpeg, ffprobe, deno
Write-Host "[2/4] Menyiapkan komponen (yt-dlp, ffmpeg, deno)..." -ForegroundColor Yellow

# yt-dlp.exe
$destYtDlp = Join-Path $InstallBinDir "yt-dlp.exe"
$bundledYtDlp = Join-Path $LocalBundleBin "yt-dlp.exe"
if (Test-Path $bundledYtDlp) {
    Copy-Item -Path $bundledYtDlp -Destination $destYtDlp -Force
    Write-Host "  [OK] yt-dlp.exe (dari paket lokal)" -ForegroundColor Green
} elseif (Test-Path $destYtDlp) {
    Write-Host "  [OK] yt-dlp.exe sudah terpasang" -ForegroundColor Green
} else {
    Download-FileSafe -Url "https://github.com/yt-dlp/yt-dlp/releases/latest/download/yt-dlp.exe" -DestPath $destYtDlp -Label "yt-dlp.exe"
    Write-Host "  [OK] yt-dlp.exe berhasil diunduh" -ForegroundColor Green
}

# ffmpeg.exe & ffprobe.exe
$destFfmpeg = Join-Path $InstallBinDir "ffmpeg.exe"
$destFfprobe = Join-Path $InstallBinDir "ffprobe.exe"
$bundledFfmpeg = Join-Path $LocalBundleBin "ffmpeg.exe"
$bundledFfprobe = Join-Path $LocalBundleBin "ffprobe.exe"

if ((Test-Path $bundledFfmpeg) -and (Test-Path $bundledFfprobe)) {
    Copy-Item -Path $bundledFfmpeg -Destination $destFfmpeg -Force
    Copy-Item -Path $bundledFfprobe -Destination $destFfprobe -Force
    Write-Host "  [OK] ffmpeg.exe & ffprobe.exe (dari paket lokal)" -ForegroundColor Green
} elseif ((Test-Path $destFfmpeg) -and (Test-Path $destFfprobe)) {
    Write-Host "  [OK] ffmpeg.exe & ffprobe.exe sudah terpasang" -ForegroundColor Green
} else {
    $ffZip = Join-Path $env:TEMP "ytdownloader_ffmpeg.zip"
    $ffExtract = Join-Path $env:TEMP "ytdownloader_ffmpeg_extract"
    try {
        if (Test-Path $ffExtract) { Remove-Item -Path $ffExtract -Recurse -Force }
        Download-FileSafe -Url "https://www.gyan.dev/ffmpeg/builds/ffmpeg-release-essentials.zip" -DestPath $ffZip -Label "FFmpeg Essentials (~80 MB)"
        Write-Host "  Mengekstrak FFmpeg..." -ForegroundColor Cyan
        Expand-Archive -Path $ffZip -DestinationPath $ffExtract -Force
        $foundFfmpeg = Get-ChildItem -Path $ffExtract -Filter "ffmpeg.exe" -Recurse | Select-Object -First 1
        $foundFfprobe = Get-ChildItem -Path $ffExtract -Filter "ffprobe.exe" -Recurse | Select-Object -First 1
        if (-not $foundFfmpeg -or -not $foundFfprobe) {
            throw "ffmpeg.exe atau ffprobe.exe tidak ditemukan di arsip."
        }
        Copy-Item -Path $foundFfmpeg.FullName -Destination $destFfmpeg -Force
        Copy-Item -Path $foundFfprobe.FullName -Destination $destFfprobe -Force
        Write-Host "  [OK] ffmpeg.exe & ffprobe.exe berhasil dipasang" -ForegroundColor Green
    } finally {
        if (Test-Path $ffZip) { Remove-Item -Path $ffZip -Force -ErrorAction SilentlyContinue }
        if (Test-Path $ffExtract) { Remove-Item -Path $ffExtract -Recurse -Force -ErrorAction SilentlyContinue }
    }
}

# deno.exe (JS runtime for full YouTube 4K/format support)
$destDeno = Join-Path $InstallBinDir "deno.exe"
$bundledDeno = Join-Path $LocalBundleBin "deno.exe"
if (Test-Path $bundledDeno) {
    Copy-Item -Path $bundledDeno -Destination $destDeno -Force
    Write-Host "  [OK] deno.exe (dari paket lokal)" -ForegroundColor Green
} elseif (Test-Path $destDeno) {
    Write-Host "  [OK] deno.exe sudah terpasang" -ForegroundColor Green
} else {
    $denoZip = Join-Path $env:TEMP "ytdownloader_deno.zip"
    $denoExtract = Join-Path $env:TEMP "ytdownloader_deno_extract"
    try {
        if (Test-Path $denoExtract) { Remove-Item -Path $denoExtract -Recurse -Force }
        Download-FileSafe -Url "https://github.com/denoland/deno/releases/latest/download/deno-x86_64-pc-windows-msvc.zip" -DestPath $denoZip -Label "Deno JS Runtime"
        Write-Host "  Mengekstrak Deno..." -ForegroundColor Cyan
        Expand-Archive -Path $denoZip -DestinationPath $denoExtract -Force
        $foundDeno = Get-ChildItem -Path $denoExtract -Filter "deno.exe" -Recurse | Select-Object -First 1
        if ($foundDeno) {
            Copy-Item -Path $foundDeno.FullName -Destination $destDeno -Force
            Write-Host "  [OK] deno.exe berhasil dipasang" -ForegroundColor Green
        } else {
            Write-Host "  [INFO] deno.exe tidak ditemukan dalam arsip (opsional)" -ForegroundColor Yellow
        }
    } catch {
        Write-Host ("  [INFO] Gagal mengunduh deno.exe (opsional): {0}" -f $_.Exception.Message) -ForegroundColor Yellow
    } finally {
        if (Test-Path $denoZip) { Remove-Item -Path $denoZip -Force -ErrorAction SilentlyContinue }
        if (Test-Path $denoExtract) { Remove-Item -Path $denoExtract -Recurse -Force -ErrorAction SilentlyContinue }
    }
}

# 3. Create Start Menu shortcut (indexed by Windows + S) and optional Desktop shortcut
Write-Host "[3/4] Membuat shortcut Start Menu (Windows + S)..." -ForegroundColor Yellow
$psExe = Join-Path $env:SystemRoot "System32\WindowsPowerShell\v1.0\powershell.exe"
$installedScript = Join-Path $InstallDir "ytdownloader.ps1"
$installedIcon = Join-Path $InstallDir "aralevytdlp.ico"
$scArgs = "-NoLogo -NoProfile -ExecutionPolicy Bypass -File `"$installedScript`""

New-AppShortcut `
    -ShortcutPath $StartMenuShortcut `
    -TargetPath $psExe `
    -Arguments $scArgs `
    -WorkingDir $InstallDir `
    -IconPath $installedIcon `
    -Description "YouTube Video (MP4 4K) & Audio (MP3) Downloader"

Write-Host ("  [OK] Start Menu: {0}" -f $StartMenuShortcut) -ForegroundColor Green

if ($CreateDesktopShortcut) {
    New-AppShortcut `
        -ShortcutPath $DesktopShortcut `
        -TargetPath $psExe `
        -Arguments $scArgs `
        -WorkingDir $InstallDir `
        -IconPath $installedIcon `
        -Description "YouTube Video (MP4 4K) & Audio (MP3) Downloader"
    Write-Host ("  [OK] Desktop   : {0}" -f $DesktopShortcut) -ForegroundColor Green
}

# 4. Register Windows Uninstall entry (per-user, no admin needed)
Write-Host "[4/4] Mendaftarkan info aplikasi di Windows..." -ForegroundColor Yellow
New-Item -Path $RegUninstallPath -Force | Out-Null
New-ItemProperty -Path $RegUninstallPath -Name "DisplayName" -Value $AppName -PropertyType String -Force | Out-Null
New-ItemProperty -Path $RegUninstallPath -Name "DisplayVersion" -Value $AppVersion -PropertyType String -Force | Out-Null
New-ItemProperty -Path $RegUninstallPath -Name "Publisher" -Value "YTDownloader" -PropertyType String -Force | Out-Null
New-ItemProperty -Path $RegUninstallPath -Name "InstallLocation" -Value $InstallDir -PropertyType String -Force | Out-Null
New-ItemProperty -Path $RegUninstallPath -Name "DisplayIcon" -Value $installedIcon -PropertyType String -Force | Out-Null
New-ItemProperty -Path $RegUninstallPath -Name "UninstallString" -Value ("cmd.exe /c `"" + (Join-Path $InstallDir "Uninstall.bat") + "`"") -PropertyType String -Force | Out-Null
New-ItemProperty -Path $RegUninstallPath -Name "NoModify" -Value 1 -PropertyType DWord -Force | Out-Null
New-ItemProperty -Path $RegUninstallPath -Name "NoRepair" -Value 1 -PropertyType DWord -Force | Out-Null

Write-Host ""
Write-Host "========================================================================" -ForegroundColor Green
Write-Host " INSTALASI SELESAI!" -ForegroundColor Green
Write-Host "========================================================================" -ForegroundColor Green
Write-Host " Cara membuka aplikasi kapan saja:" -ForegroundColor White
Write-Host "   1. Tekan tombol [Windows + S]" -ForegroundColor Cyan
Write-Host "   2. Ketik: YT Downloader" -ForegroundColor Cyan
Write-Host "   3. Tekan Enter!" -ForegroundColor Cyan
Write-Host ""

if (-not $NoLaunchPrompt) {
    $launch = (Read-Host "Buka YT Downloader sekarang? [Y/n]").Trim()
    if ($launch -eq "" -or $launch -match "^[Yy]") {
        Start-Process -FilePath $psExe -ArgumentList $scArgs -WorkingDirectory $InstallDir
    }
}
