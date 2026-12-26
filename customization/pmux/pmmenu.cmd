@echo off
rem Labelled session menu for pmux (Ctrl+b s). Notes come from each session's @note.
rem   pmmenu.cmd show SESSION   open the menu now, then store it on every session's "s" key
rem   pmmenu.cmd refresh        only store it; the stored menu runs this right after opening
rem A stored menu opens at built-in speed because no script has to start first.
rem Uses bind-key, not source-file: source-file resets all other custom keys.
rem Screens under 120 columns (a phone) get short rows: number and name fill 21 characters, no year.
rem Window counts: always on a PC (1w, 3w); on a phone only from 2 up, so names keep their room.
rem Hooks in .psmux.conf run "refresh" when a window opens or closes, so counts stay current.
rem The key press picks by width/120, which is 0 on a phone (pmux 3.4.0 has no working e|<).
rem Repeated menu-navigate steps start the highlight on the current session, like the
rem original list; pmux 3.4.0 moves one row per call whatever number it is given.
rem The first press after a pmux restart is not stored yet, so it starts at the top.
rem shortcut: other outside changes show on the second key press, and "!" and double quotes in notes are dropped.
setlocal EnableExtensions EnableDelayedExpansion
chcp 65001 >nul
set "cur="
if "%~1"=="show" for /f "tokens=1*" %%a in ("%*") do set "cur=%%b"
set "Jan=01"&set "Feb=02"&set "Mar=03"&set "Apr=04"&set "May=05"&set "Jun=06"
set "Jul=07"&set "Aug=08"&set "Sep=09"&set "Oct=10"&set "Nov=11"&set "Dec=12"
set n=0
rem line: Fri Dec 18 00:36:19 2026 windows name|note
for /f "tokens=2-6* delims= " %%a in ('psmux ls -F "#{t:session_created} #{session_windows} #{session_name}|#{@note}"') do (
  for /f "tokens=1* delims=|" %%g in ("%%f") do (
    set /a n+=1
    set "day=0%%b"
    set "note=%%h"
    if defined note set "note=!note:"=!"
    set "key="
    for %%k in (0 1 2 3 4 5 6 7 8 9) do if "%%g"=="%%k" set "key=%%k"
    set "name!n!=%%g"
    set "wins!n!=%%e"
    set "wide=%%ew "
    set "text!n!=%%d-!%%a!-!day:~-2! %%c !wide:~0,3! !note!"
    set "note!n!=!note!"
    set "date!n!=!%%a!-!day:~-2! %%c"
    set "rest!n!="!key!" "switch-client -t %%g""
  )
)
if %n%==0 exit /b 1
if defined cur (
  call :build "!cur!"
  for /f %%w in ('psmux display-message -p -t "!cur!" "#{client_width}"') do if %%w lss 120 set "items=!slim!"
  psmux display-menu -t "!cur!" -T "Sessions" !items!
)
for /l %%i in (1,1,%n%) do (
  call :build "!name%%i!"
  psmux -t "!name%%i!" bind-key s if-shell -F "#{e|/:#{client_width},120}" "display-menu -T Sessions !items:"=\"!!down! ; run-shell \"cmd /c pmmenu refresh\"" "display-menu -T Sessions !slim:"=\"!!down! ; run-shell \"cmd /c pmmenu refresh\""
)
exit /b 0

:build
set "items="
set "slim="
set "down="
set "steps="
set "step= ; menu-navigate 1"
for /l %%j in (1,1,%n%) do (
  set "mark=."
  if "!name%%j!"=="%~1" set "mark=*"&set "down=!steps!"
  set "steps=!steps!!step!"
  set items=!items! "!name%%j!!mark! !text%%j!" !rest%%j!
  set "row=!name%%j!!mark! !note%%j!"
  set "tag="
  set "keep=21 19"
  if !wins%%j! gtr 1 set "tag= !wins%%j!w"&set "keep=18 16"
  if !wins%%j! gtr 9 set "keep=17 15"
  for /f "tokens=1,2" %%k in ("!keep!") do (
    if not "!row:~%%k,1!"=="" set "row=!row:~0,%%l!.."
    set "row=!row!                     "
    set "row=!row:~0,%%k!!tag!"
  )
  set slim=!slim! "!row! !date%%j!" !rest%%j!
)
exit /b 0
