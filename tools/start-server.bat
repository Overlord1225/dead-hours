@echo off
rem Double-click to host a Dead Hours server. Keep this file next to DeadHours.exe.
cd /d "%~dp0"
if not exist DeadHours.console.exe (
    echo DeadHours.console.exe is not in this folder. Put start-server.bat next to it.
    pause
    exit /b 1
)
DeadHours.console.exe --headless -- --server --upnp --config server.cfg
echo.
echo The server has stopped.
pause
