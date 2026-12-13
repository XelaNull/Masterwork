@echo off
rem Builds Domesday.exe with the C# compiler that ships with Windows (.NET Framework 4.x). No installs needed.
setlocal
set CSC=%WINDIR%\Microsoft.NET\Framework64\v4.0.30319\csc.exe
if not exist "%CSC%" ( echo C# compiler not found at %CSC% & exit /b 1 )
"%CSC%" /nologo /optimize+ /platform:x64 /codepage:65001 /target:exe /out:"%~dp0Domesday.exe" /r:System.dll /r:System.Core.dll /r:System.Drawing.dll /r:System.Web.Extensions.dll "%~dp0src\*.cs"
exit /b %ERRORLEVEL%

