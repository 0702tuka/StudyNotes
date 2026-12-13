@echo off
setlocal
cd /d "%~dp0"
where flutter >nul 2>nul
if errorlevel 1 (
  echo [ERROR] Flutter was not found on PATH. Run setup_windows.bat first.
  pause
  exit /b 1
)
echo Connected devices:
call flutter devices
echo.
echo Starting StudyNote on the first Android device/emulator...
echo If no device is listed, start an emulator in Android Studio
echo (Device Manager) or connect an Android phone with USB debugging on.
echo.
call flutter run
echo.
echo App stopped. If an error is shown above, send a screenshot.
pause
