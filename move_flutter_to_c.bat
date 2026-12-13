@echo off
setlocal
cd /d "%~dp0"
set LOG=%~dp0move_flutter_log.txt
echo Moving Flutter SDK from D:\src\flutter to C:\src\flutter > "%LOG%"
echo This copies several GB and can take a few minutes. >> "%LOG%"
if not exist "C:\src" mkdir "C:\src"
robocopy "D:\src\flutter" "C:\src\flutter" /E /NFL /NDL /NJH /NJS /NP >> "%LOG%" 2>&1
echo robocopy exit code: %ERRORLEVEL% >> "%LOG%"
echo Updating PATH to C:\src\flutter\bin >> "%LOG%"
powershell -NoProfile -ExecutionPolicy Bypass -Command "$p=[Environment]::GetEnvironmentVariable('Path','User'); $p=$p -replace 'D:\\src\\flutter\\bin','C:\src\flutter\bin'; if ($p -notlike '*C:\src\flutter\bin*') { $p='C:\src\flutter\bin;'+$p }; [Environment]::SetEnvironmentVariable('Path',$p,'User'); Write-Output $p" >> "%LOG%" 2>&1
set PATH=C:\src\flutter\bin;%PATH%
echo --- flutter --version (from C drive) --- >> "%LOG%"
call C:\src\flutter\bin\flutter.bat --version >> "%LOG%" 2>&1
echo --- flutter doctor --- >> "%LOG%"
call C:\src\flutter\bin\flutter.bat doctor >> "%LOG%" 2>&1
echo Done. Opening log...
start "" notepad "%LOG%"
pause
