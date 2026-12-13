@echo off
setlocal
cd /d "%~dp0"
set LOG=%~dp0fix_flutter_log.txt
echo Fixing Flutter SDK at D:\src\flutter ... > "%LOG%"
echo Step 1: removing Zone.Identifier marker files >> "%LOG%"
powershell -NoProfile -ExecutionPolicy Bypass -Command "Get-ChildItem -Path 'D:\src\flutter' -Recurse -Force -ErrorAction SilentlyContinue | Where-Object { $_.Name -like '*Zone.Identifier*' } | ForEach-Object { Write-Output $_.FullName; Remove-Item -LiteralPath $_.FullName -Force -ErrorAction SilentlyContinue }" >> "%LOG%" 2>&1
echo Step 2: allowing local PowerShell scripts for this user >> "%LOG%"
powershell -NoProfile -ExecutionPolicy Bypass -Command "Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope CurrentUser -Force" >> "%LOG%" 2>&1
echo Step 3: unblocking SDK files >> "%LOG%"
powershell -NoProfile -ExecutionPolicy Bypass -Command "Get-ChildItem -Path 'D:\src\flutter' -Recurse -File -ErrorAction SilentlyContinue | Unblock-File -ErrorAction SilentlyContinue" >> "%LOG%" 2>&1
echo Step 4: flutter --version >> "%LOG%"
call flutter --version >> "%LOG%" 2>&1
echo Step 5: flutter doctor >> "%LOG%"
call flutter doctor >> "%LOG%" 2>&1
echo Done. Opening log...
start "" notepad "%LOG%"
pause
