@echo off
setlocal
title Student Loan System

rem MySQL service control requires an elevated console.
net session >nul 2>&1
if errorlevel 1 (
    echo Requesting Administrator access...
    powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
    exit /b
)

choice /C YN /N /M "Start MySQL, API, and the HTML/CSS site on localhost? [Y/N] "
if errorlevel 2 exit /b 0

powershell.exe -NoProfile -ExecutionPolicy Bypass -NoExit -File "%~dp0run-system.ps1" -MySqlService "MySQL80"
endlocal
