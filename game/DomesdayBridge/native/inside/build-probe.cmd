@echo off
rem Builds the do-nothing probe DLL from probe.il with the assembler that is part of Windows (ilasm.exe).
rem   build-probe.cmd             the DLL is made beside this file
rem   build-probe.cmd "folder"    the DLL is made in that folder (for example the installed mod's native\inside)
rem It builds only. Nothing is loaded and the game is not touched. See README.md.
setlocal
set "ILASM=%WINDIR%\Microsoft.NET\Framework64\v4.0.30319\ilasm.exe"
if not exist "%ILASM%" (
  echo ilasm.exe was not found at %ILASM%
  exit /b 2
)
set "OUT=%~1"
if "%OUT%"=="" set "OUT=%~dp0."
if not exist "%OUT%\" mkdir "%OUT%"
"%ILASM%" /nologo /quiet /dll /pe64 /x64 "/output=%OUT%\DomesdayProbe.dll" "%~dp0probe.il"
if errorlevel 1 (
  echo The probe was NOT built.
  exit /b 1
)
echo Built %OUT%\DomesdayProbe.dll
endlocal
