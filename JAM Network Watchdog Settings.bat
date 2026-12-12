@echo off
title JAM Network Watchdog Settings
start "" powershell.exe -NoProfile -STA -WindowStyle Hidden -ExecutionPolicy Bypass -File "%~dp0data\watchdog-settings.ps1"
