@echo off
setlocal
rem Publishes the newest version of one game.
rem For each game, copy this file and give the copy the game's name, such as "Space Racer.cmd".
rem That name is also what the launcher shows, so keep it the same for every version.
set "GAME=%~n0"

rem VS Code saves files as UTF-8, so this makes accents in the folder below work.
chcp 65001 >nul

rem The folder with the game's versions in it: 0.0.1, 0.0.2 and so on. Change it if you keep them somewhere else.
set "VERSIONS=%~dp0Builds\%GAME%"

call "%~dp0publish.cmd"
