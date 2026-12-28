@echo off
title Fatal Fists auto update
echo Starting Fatal Fists auto update...
powershell -NoProfile -ExecutionPolicy Bypass -Command "$u='https://raw.githubusercontent.com/YoloBotRobo/fatal-fists-roblox/main/tools/Update-FatalFists.ps1'; $f=Join-Path $env:TEMP 'Update-FatalFists.ps1'; Invoke-WebRequest -UseBasicParsing -Uri $u -OutFile $f; & $f"
echo.
echo The update window closed. Double-click this file to start it again.
pause
