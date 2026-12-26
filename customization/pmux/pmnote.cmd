@echo off
rem Set a pmux session's note and update the Ctrl+b s menu right away.
rem   pmnote 2 msxp bugfix
setlocal EnableExtensions DisableDelayedExpansion
if [%2]==[] (
  echo usage: pmnote SESSION NOTE   e.g. pmnote 2 msxp bugfix
  exit /b 1
)
set "session=%~1"
set "note=%~2"
:more
if [%3]==[] goto save
set "note=%note% %~3"
shift /3
goto more
:save
psmux has-session -t "%session%" 2>nul
if errorlevel 1 (
  echo pmnote: no session named "%session%"
  exit /b 1
)
psmux set-option -t "%session%" @note "%note%" || exit /b 1
call "%~dp0pmmenu.cmd" refresh

