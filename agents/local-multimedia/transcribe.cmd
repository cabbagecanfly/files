@echo off
setlocal
"{{TOOLKIT}}\audio-env\Scripts\python.exe" "{{TOOLKIT}}\transcribe.py" %*
exit /b %errorlevel%
