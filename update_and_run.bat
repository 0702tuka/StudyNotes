@echo off
setlocal
echo Updating C:\src\studynote from this folder...
robocopy "%~dp0." "C:\src\studynote" /E /NFL /NDL /NJH /NJS /NP /XD build .dart_tool
cd /d "C:\src\studynote"
call C:\src\flutter\bin\flutter.bat pub get
echo Starting StudyNote...
call C:\src\flutter\bin\flutter.bat run -d windows
echo.
echo App stopped. If an error is shown above, send a screenshot.
pause
