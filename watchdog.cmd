@echo off
rem Gateway watchdog — checks if port 18789 is alive, restarts if dead
netstat -ano 2>nul | findstr "127.0.0.1:18789" | findstr "LISTENING" >nul 2>&1
if %ERRORLEVEL% NEQ 0 (
    echo [%date% %time%] Gateway DOWN — restarting... >> "%USERPROFILE%\.openclaw\logs\watchdog.log"
    set "TMPDIR=%USERPROFILE%\AppData\Local\Temp"
    set "OPENCLAW_GATEWAY_PORT=18789"
    start "OpenClawGateway" /MIN "C:\Program Files\nodejs\node.exe" "%USERPROFILE%\AppData\Roaming\npm\node_modules\openclaw\dist\index.js" gateway --port 18789
)
