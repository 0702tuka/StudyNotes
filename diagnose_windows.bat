@echo off
setlocal
cd /d "%~dp0"
set LOG=%~dp0diagnose_log.txt
echo StudyNote diagnose > "%LOG%"
ver >> "%LOG%" 2>&1
echo. >> "%LOG%"
echo --- where flutter --- >> "%LOG%"
where flutter >> "%LOG%" 2>&1
echo. >> "%LOG%"
echo --- flutter --version --- >> "%LOG%"
call flutter --version >> "%LOG%" 2>&1
echo. >> "%LOG%"
echo --- flutter doctor --- >> "%LOG%"
call flutter doctor >> "%LOG%" 2>&1
echo. >> "%LOG%"
echo --- flutter devices --- >> "%LOG%"
call flutter devices >> "%LOG%" 2>&1
echo Done. Opening the log file...
start "" notepad "%LOG%"
echo.
echo If Notepad did not open, open diagnose_log.txt in this folder.
pause
