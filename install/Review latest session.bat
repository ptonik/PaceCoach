@echo off
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0review.ps1"
if errorlevel 1 (
  if exist "%~dp0Review PaceCoach.html" start "" "%~dp0Review PaceCoach.html"
  pause
)
