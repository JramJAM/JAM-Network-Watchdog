@echo off
setlocal EnableExtensions DisableDelayedExpansion
title JAM Network Watchdog Settings
set "WATCHDOG_EDITOR=%~dp0src\watchdog-settings.ps1"
if not exist "%~dp0..\JAM Network Watchdog.bat" goto launch
if exist "%~dp0watchdog-settings.ps1" set "WATCHDOG_EDITOR=%~dp0watchdog-settings.ps1"
:launch
if /i "%~nx0"=="settings.bat" set "WATCHDOG_EDITOR=%~dp0app\watchdog-settings.ps1"
if not exist "%WATCHDOG_EDITOR%" (
    echo Settings is missing. Extract the entire JAM Network Watchdog ZIP and try again.
    pause
    exit /b 1
)
start "" "%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -NonInteractive -STA -WindowStyle Hidden -ExecutionPolicy Bypass -File "%WATCHDOG_EDITOR%"
