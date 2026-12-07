@echo off
title Uninstall YT Downloader
setlocal
set "TMP_PS=%TEMP%\ytdownloader_uninstall.ps1"
copy /y "%~dp0uninstall.ps1" "%TMP_PS%" >nul
pushd "%TEMP%"
powershell -NoLogo -NoProfile -ExecutionPolicy Bypass -File "%TMP_PS%"
popd
del /f /q "%TMP_PS%" >nul 2>&1
endlocal
