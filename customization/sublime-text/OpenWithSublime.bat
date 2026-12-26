@echo off
rem Adds "Open with Sublime Text" to the right-click menu of files, folders and the empty space in a folder.
rem Only for the current user, so it needs no admin rights. Run it again if Sublime Text moves.
setlocal
set "exe=%~dp0Sublime Text 3\sublime_text.exe"
:find
if exist "%exe%" goto add
set "folder="
set /p "folder=Folder that sublime_text.exe is in: "
if not defined folder exit /b 1
set "folder=%folder:"=%"
set "exe=%folder%\sublime_text.exe"
if not exist "%exe%" echo Not found: "%exe%"
goto find

:add
call :menu "*" 1 || goto failed
call :menu "Directory" 1 || goto failed
call :menu "Directory\Background" V || goto failed
echo Done. The menu now opens "%exe%"
pause
exit /b 0

:failed
echo Could not add the menu. See the error above.
pause
exit /b 1

:menu
set "key=HKCU\Software\Classes\%~1\shell\Sublime Text"
reg add "%key%" /ve /d "Open with Sublime Text" /f >nul || exit /b 1
reg add "%key%" /v Icon /d "%exe%,0" /f >nul || exit /b 1
rem The ^ keeps the path inside quotes for cmd, so folder names with & work.
reg add "%key%\command" /ve /d ^"\"%exe%\" \"%%%~2\"^" /f >nul
exit /b %errorlevel%
