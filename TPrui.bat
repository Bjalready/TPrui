@echo off
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0TPrui.ps1"
start "" "%~dp0TeknoParrotUi.exe"
Pause

