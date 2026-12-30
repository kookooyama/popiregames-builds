@echo off
rem Double-click to publish the newest version of every game in the Builds folder.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\publish.ps1" %*
set result=%errorlevel%
echo.
pause
exit /b %result%
