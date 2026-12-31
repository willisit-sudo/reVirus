@echo off
cd /d "%~dp0"
godot.exe --path . --rendering-method gl_compatibility --log-file "%CD%\launcher.log"
if errorlevel 1 pause
