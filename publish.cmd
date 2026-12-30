@echo off
rem Double-click to publish the newest version of every game in the Builds folder.
rem Copies of template.cmd use this too, to publish just one game.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\publish.ps1" %*
set result=%errorlevel%
echo.
pause
exit /b %result%
