@echo off
rem Hermes Agent offline installer - double click to run
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0install-offline.ps1" %*
echo.
echo Done. If something failed, send the newest file in the logs folder to your teacher.
pause
