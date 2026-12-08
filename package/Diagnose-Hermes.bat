@echo off
rem Collect diagnostics for troubleshooting
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0diagnose.ps1" %*
pause
