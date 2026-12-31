@echo off
setlocal
title Student Loan API

rem MySQL service control requires an elevated console.
net session >nul 2>&1
if errorlevel 1 (
    echo Requesting Administrator access...
    powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
    exit /b
)

powershell.exe -NoProfile -ExecutionPolicy Bypass -NoExit -File "%~dp0run-system.ps1" -MySqlService "MySQL80" -BackendOnly -AllowAllCors
endlocal
