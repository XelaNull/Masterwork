@echo off
rem Double-click to take the Domesday mod out of Manor Lords. Your mod records are kept. If Domesday's installer put
rem UE4SS into the game, it asks whether to take that out too. "Uninstall.cmd -WhatIf" only shows what it would do.
title Domesday uninstaller
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0uninstall.ps1" %*
echo.
pause
