@echo off
REM Inicia el servidor local (accesible desde el telefono en la misma Wi-Fi).
cd /d %~dp0\..\backend
if not exist .venv\Scripts\activate.bat (
  echo Primero ejecute scripts\setup_backend.bat
  pause & exit /b 1
)
call .venv\Scripts\activate.bat
python -m app.main
pause
