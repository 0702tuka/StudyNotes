@echo off
setlocal
cd /d "%~dp0"
echo ============================================
echo  StudyNote Windows setup
echo ============================================
echo.
where flutter >nul 2>nul
if errorlevel 1 (
  echo [ERROR] Flutter was not found on PATH.
  echo Install Flutter first. See WINDOWS_SETUP_JA.txt step 2.
  echo.
  pause
  exit /b 1
)
echo [1/4] Flutter version:
call flutter --version
if errorlevel 1 goto :fail
echo.
echo [2/4] Checking Android toolchain (flutter doctor):
call flutter doctor
echo.
echo [3/4] Accepting Android licenses (press y for each):
call flutter doctor --android-licenses
echo.
echo [4/4] Downloading packages (flutter pub get):
call flutter pub get
if errorlevel 1 goto :fail
echo.
echo Setup finished. Next: run_android.bat
echo.
pause
exit /b 0
:fail
echo.
echo [ERROR] A step failed. Send a screenshot of this window.
pause
exit /b 1
