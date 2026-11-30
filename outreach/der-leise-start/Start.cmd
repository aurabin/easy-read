@echo off
setlocal
chcp 65001 >nul
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0DerLeiseStart.ps1" %*
set "code=%errorlevel%"
echo.
pause
exit /b %code%
