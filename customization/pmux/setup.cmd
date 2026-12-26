@echo off
rem Double-click to install pmux with this config. Everything after this file runs in PowerShell 7.
set "PATH=%PATH%;%ProgramFiles%\PowerShell\7"
where /q pwsh.exe || winget install --id Microsoft.PowerShell --exact --source winget --accept-package-agreements --accept-source-agreements
where /q pwsh.exe || (echo PowerShell 7 is not available. Open a new window and run this again, or install it from https://aka.ms/powershell & pause & exit /b 1)
rem Bypass applies to this one run only.
pwsh.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0setup.ps1"
pause
