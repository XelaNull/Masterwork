@echo off
rem Starts the save editor (Domesday.exe, in this folder) and opens it in your browser. Builds the program first if
rem needed.
cd /d "%~dp0"
if not exist "Domesday.exe" call "%~dp0build.cmd"
if not exist "Domesday.exe" ( echo Build failed. & pause & exit /b 1 )
rem Already running? Then just open it in the browser.
curl -s -o nul --max-time 2 http://localhost:8765/api/status && ( start "" http://localhost:8765/ & exit /b 0 )
start "Domesday" "%~dp0Domesday.exe" %*
rem Windows Smart App Control can block a freshly built Domesday.exe. If it has not started after a few seconds,
rem run the same code inside PowerShell instead (run.ps1 compiles it in memory; no new program file is made).
timeout /t 6 /nobreak >nul
curl -s -o nul --max-time 2 http://localhost:8765/api/status && exit /b 0
echo Domesday.exe did not start (Windows may have blocked it). Starting it inside PowerShell instead...
start "Domesday" powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0run.ps1" %*
