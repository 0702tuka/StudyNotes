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
echo Building Windows release (first build takes several minutes)...
call flutter build windows --release
if errorlevel 1 (
  echo.
  echo [ERROR] Build failed. Send a screenshot of this window.
  pause
  exit /b 1
)
echo.
echo Done: build\windows\x64\runner\Release\studynote.exe
echo Keep the whole Release folder together when copying.
pause
