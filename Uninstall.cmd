@echo off
rem Double-click to take Masterwork (the mod) out of Manor Lords. Your mod records are kept. If Masterwork's installer
rem put UE4SS into the game, it asks whether to take that out too. "Uninstall.cmd -WhatIf" only shows what it would do.
rem The uninstaller itself is game\installer\uninstall.ps1; this file only starts it.
title Masterwork uninstaller
if not exist "%~dp0game\installer\uninstall.ps1" (
  echo.
  echo The uninstaller's files are not here. If you opened Uninstall.cmd from inside the zip file,
  echo right-click the zip, choose "Extract All...", and run Uninstall.cmd from the folder that comes out.
  echo.
  pause
  exit /b 1
)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0game\installer\uninstall.ps1" %*
echo.
pause
