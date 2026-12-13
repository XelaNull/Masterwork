@echo off
rem Double-click to install or update Masterwork for Manor Lords: the mod, and UE4SS if the game has none (it asks
rem first, and downloads UE4SS's official release when this folder brings no copy). The mod only.
rem Safe to run again. "Install.cmd -WhatIf" only shows what it would do and downloads nothing.
rem The installer itself is game\installer\install.ps1; this file only starts it.
title Masterwork installer
if not exist "%~dp0game\installer\install.ps1" (
  echo.
  echo The installer's files are not here. If you opened Install.cmd from inside the zip file,
  echo right-click the zip, choose "Extract All...", and run Install.cmd from the folder that comes out.
  echo.
  pause
  exit /b 1
)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0game\installer\install.ps1" %*
echo.
pause
