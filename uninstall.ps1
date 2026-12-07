[CmdletBinding()]
param(
    [switch]$Silent
)

$ErrorActionPreference = "SilentlyContinue"

$InstallDir = Join-Path $env:LOCALAPPDATA "YTDownloader"
$StartMenuShortcut = Join-Path ([Environment]::GetFolderPath("Programs")) "YT Downloader.lnk"
$DesktopShortcut = Join-Path ([Environment]::GetFolderPath("Desktop")) "YT Downloader.lnk"
$RegUninstallPath = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\YTDownloader"

if (-not $Silent) {
    Clear-Host
    Write-Host "+======================================================================+" -ForegroundColor Yellow
    Write-Host "|                   UNINSTALL YT DOWNLOADER                            |" -ForegroundColor White
    Write-Host "+======================================================================+" -ForegroundColor Yellow
    Write-Host ""
    $confirm = (Read-Host "Hapus YT Downloader dari PC ini? (Folder hasil download tidak dihapus) [y/N]").Trim()
    if ($confirm -notmatch "^[Yy]") {
        Write-Host "Dibatalkan." -ForegroundColor Gray
        exit 0
    }
}

if (Test-Path $StartMenuShortcut) {
    Remove-Item -Path $StartMenuShortcut -Force
    Write-Host "[OK] Shortcut Start Menu dihapus" -ForegroundColor Green
}

if (Test-Path $DesktopShortcut) {
    Remove-Item -Path $DesktopShortcut -Force
    Write-Host "[OK] Shortcut Desktop dihapus" -ForegroundColor Green
}

if (Test-Path $RegUninstallPath) {
    Remove-Item -Path $RegUninstallPath -Recurse -Force
    Write-Host "[OK] Entri Uninstall Windows dihapus" -ForegroundColor Green
}

if (Test-Path $InstallDir) {
    Remove-Item -Path $InstallDir -Recurse -Force
    Write-Host ("[OK] Folder aplikasi dihapus: {0}" -f $InstallDir) -ForegroundColor Green
}

Write-Host ""
Write-Host "YT Downloader telah berhasil di-uninstall." -ForegroundColor Cyan
if (-not $Silent) {
    Read-Host "Tekan Enter untuk menutup"
}
