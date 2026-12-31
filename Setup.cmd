@echo off
cd /d "%~dp0"
where py >nul 2>nul
if errorlevel 1 (
  python tools\setup.py %*
) else (
  py -3 tools\setup.py %*
)
if errorlevel 1 (
  echo Setup did not finish. See README.md for the required tools.
  pause
  exit /b 1
)
call godot\Play.cmd
