@echo off
rem Double-click when something goes wrong: it puts UE4SS's log and the mod's own log lines on the clipboard, ready to
rem paste into a bug report (Ctrl+V). It changes nothing in the game. Your Windows user name is taken out of the text.
rem "copy-logs.cmd -WhatIf" only shows what it would copy. "copy-logs.cmd -LogsOut file.txt" writes a file instead.
rem The work is done by install.ps1 beside this file (its -CopyLogs part), which also finds the game.
title Masterwork: copy the logs
if not exist "%~dp0install.ps1" (
  echo.
  echo install.ps1 should be next to this file and is not. Download Masterwork again and unpack all of it.
  echo.
  pause
  exit /b 1
)
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0install.ps1" -CopyLogs %*
echo.
pause
