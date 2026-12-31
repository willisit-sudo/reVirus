@echo off
cd /d "%~dp0"
echo Starting reVirus in OpenXR. Keep the game window focused for keyboard and mouse input.
echo Home recenters your seat. F10 pauses. For diagnostics see vr.log and vr-engine.log.
godot.exe --path . --xr-mode on --rendering-method mobile --rendering-driver vulkan --log-file "%CD%\vr-engine.log" -- --vr >vr.log 2>&1
if errorlevel 1 (
    type vr.log
    echo Check your active OpenXR runtime and Vulkan graphics driver.
    pause
)
