@echo off
title Build Offline Bundle - YT Downloader
setlocal
powershell -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0build-bundle.ps1"
if errorlevel 1 (
    echo.
    echo [ERROR] Gagal membuat paket offline.
    pause
    exit /b 1
)
pause
endlocal
