@echo off
rem Starts the native helper beside the game by hand, READ-ONLY: the part that can write is not compiled in,
rem so it cannot change a byte of the game. It prints where the game's program sits in memory and answers the
rem mod's looks (reads only). Start the game first. The window closes when the game does.
title Domesday native helper (read-only)
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0companion.ps1"
echo.
echo The helper has ended (exit code %errorlevel%). What it did is in the mod's io folder, in native_log.txt.
pause
