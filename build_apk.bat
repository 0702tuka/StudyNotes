@echo off
setlocal
cd /d "%~dp0"
where flutter >nul 2>nul
if errorlevel 1 (
  echo [ERROR] Flutter was not found on PATH. Run setup_windows.bat first.
  pause
  exit /b 1
)
echo Building release APK (first build takes several minutes)...
call flutter build apk --release
if errorlevel 1 (
  echo.
  echo [ERROR] Build failed. Send a screenshot of this window.
  pause
  exit /b 1
)
echo.
echo Done: build\app\outputs\flutter-apk\app-release.apk
echo Copy that APK to an Android phone/tablet and open it to install.
pause
