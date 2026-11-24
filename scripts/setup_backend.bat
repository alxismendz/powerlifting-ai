@echo off
REM ============================================================
REM  Powerlifting AI - Instalacion del backend en Windows
REM  Crea el entorno virtual, instala dependencias y descarga el modelo.
REM ============================================================
cd /d %~dp0\..
where py >nul 2>nul
if errorlevel 1 (
  echo ERROR: no se encontro el lanzador "py". Instale Python 3.11 desde python.org
  echo y marque "Add python.exe to PATH".
  pause & exit /b 1
)
if not exist backend\.venv (
  echo [1/4] Creando entorno virtual con Python 3.11...
  py -3.11 -m venv backend\.venv || py -3 -m venv backend\.venv
)
call backend\.venv\Scripts\activate.bat
echo [2/4] Instalando dependencias...
python -m pip install --upgrade pip
pip install -r backend\requirements-dev.txt || (pause & exit /b 1)
echo [3/4] Descargando modelo de pose...
python scripts\download_models.py || (pause & exit /b 1)
if not exist .env copy .env.example .env >nul
echo [4/4] Ejecutando pruebas...
cd backend && python -m pytest && cd ..
echo.
echo Listo. Inicie el servidor con scripts\run_backend.bat
pause
