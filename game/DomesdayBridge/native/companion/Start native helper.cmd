@echo off
rem Starts the native helper beside the game by hand, able to read and to write (compare, then write).
rem The mod starts the same thing by itself, hidden, when its setting "Native helper" is On: this file is for a
rem player who would rather start it and see it. Start the game first. The window closes when the game does.
title Domesday native helper
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0companion.ps1" -Write
echo.
echo The helper has ended (exit code %errorlevel%). What it did is in the mod's io folder, in native_log.txt.
pause
