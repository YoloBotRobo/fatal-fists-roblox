@echo off
title Fatal Fists auto update
echo Starting Fatal Fists auto update...
curl.exe -fsSL -o "%TEMP%\Update-FatalFists.ps1" "https://raw.githubusercontent.com/YoloBotRobo/fatal-fists-roblox/main/tools/Update-FatalFists.ps1"
if errorlevel 1 (
  echo Could not download the update script. Check your internet connection.
  pause
  exit /b 1
)
powershell -NoProfile -ExecutionPolicy Bypass -File "%TEMP%\Update-FatalFists.ps1"
echo.
echo The update window closed. Double-click this file to start it again.
pause
