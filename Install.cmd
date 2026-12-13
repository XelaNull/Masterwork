@echo off
rem Double-click to install or update Domesday for Manor Lords: the mod, UE4SS if the game has none (it asks
rem first), and the editor. Safe to run again. "Install.cmd -WhatIf" only shows what it would do.
title Domesday installer
if not exist "%~dp0install.ps1" (
  echo.
  echo The installer's files are not here. If you opened Install.cmd from inside the zip file,
  echo right-click the zip, choose "Extract All...", and run Install.cmd from the folder that comes out.
  echo.
  pause
  exit /b 1
)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0install.ps1" %*
echo.
pause
