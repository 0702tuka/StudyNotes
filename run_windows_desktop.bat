@echo off
setlocal
cd /d "%~dp0"
where flutter >nul 2>nul
if errorlevel 1 (
  echo [ERROR] Flutter was not found on PATH. See WINDOWS_SETUP_JA.txt.
  pause
  exit /b 1
)
call flutter config --enable-windows-desktop >nul
call flutter pub get
if errorlevel 1 goto :fail
echo Starting StudyNote for Windows desktop...
echo First build takes several minutes. Visual Studio 2022 with the
echo "Desktop development with C++" workload is required.
call flutter run -d windows
echo.
echo App stopped. If an error is shown above, send a screenshot.
pause
exit /b 0
:fail
echo [ERROR] flutter pub get failed. Send a screenshot of this window.
pause
exit /b 1
