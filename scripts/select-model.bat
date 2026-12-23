@echo off
setlocal
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0select-model.ps1" %*
exit /b %ERRORLEVEL%
