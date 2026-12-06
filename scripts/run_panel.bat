@echo off
REM Panel de escritorio de Powerlifting AI (solo lectura).
REM Uso: scripts\run_panel.bat [ruta de la base de datos]
REM Por defecto usa data\powerlifting.db; para la base de prueba:
REM   scripts\run_panel.bat data\pruebas_etapa6.db
setlocal
cd /d "%~dp0.."
set "DB=%~1"
if "%DB%"=="" set "DB=data\powerlifting.db"
if exist backend\.venv\Scripts\pythonw.exe (
  set "PY=backend\.venv\Scripts\pythonw.exe"
) else (
  set "PY=pythonw"
)
start "" "%PY%" -m desktop.panel --db "%DB%"
