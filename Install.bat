@echo off
title Instalasi YT Downloader
setlocal
powershell -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%~dp0install.ps1"
if errorlevel 1 (
    echo.
    echo [ERROR] Terjadi kesalahan saat instalasi.
    pause
    exit /b 1
)
endlocal
