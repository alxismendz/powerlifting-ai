@echo off
REM ============================================================
REM  Powerlifting AI - Verificacion del entorno en Windows (etapa 5)
REM  Ejecuta, en orden, y guarda todo en logs\verificacion_windows.txt:
REM    1. Version de Python del entorno (se exige 3.11)
REM    2. Pruebas del backend (pytest) y lint (ruff)
REM    3. flutter analyze y flutter test
REM    4. flutter build apk --debug
REM    5. Instalacion en el telefono conectado por USB (adb)
REM  Uso: scripts\verify_windows.bat   (desde cualquier carpeta)
REM ============================================================
setlocal EnableDelayedExpansion
cd /d %~dp0\..
if not exist logs mkdir logs
set LOG=%CD%\logs\verificacion_windows.txt
echo Verificacion Powerlifting AI - %DATE% %TIME% > "%LOG%"
git log -1 --oneline >> "%LOG%" 2>&1
set FALLOS=0

echo.
echo [1/5] Python del entorno virtual...
if not exist backend\.venv\Scripts\python.exe (
  py -3.11 -m venv backend\.venv >> "%LOG%" 2>&1 || (echo ERROR: no se pudo crear el entorno con Python 3.11 & set /a FALLOS+=1 & goto flutter)
)
call backend\.venv\Scripts\activate.bat
python --version >> "%LOG%" 2>&1
python -c "import sys; sys.exit(0 if sys.version_info[:2]==(3,11) else 1)" || (echo AVISO: el entorno no es Python 3.11 >> "%LOG%" & echo AVISO: el entorno no es Python 3.11 & set /a FALLOS+=1)
python -m pip install -q -r backend\requirements-dev.txt >> "%LOG%" 2>&1
python scripts\download_models.py >> "%LOG%" 2>&1

echo [2/5] Pruebas del backend...
pushd backend
echo ===== pytest ===== >> "%LOG%"
python -m pytest -q -rxX >> "%LOG%" 2>&1 || (echo FALLO: pytest & set /a FALLOS+=1)
echo ===== ruff ===== >> "%LOG%"
ruff check app core tests >> "%LOG%" 2>&1 || (echo FALLO: ruff & set /a FALLOS+=1)
popd

:flutter
echo [3/5] flutter analyze y flutter test...
pushd mobile
echo ===== flutter --version ===== >> "%LOG%"
call flutter --version >> "%LOG%" 2>&1
call flutter pub get >> "%LOG%" 2>&1
echo ===== flutter analyze ===== >> "%LOG%"
call flutter analyze >> "%LOG%" 2>&1
findstr /R /C:"^ *error " /C:"^ *warning " "%LOG%" >nul && (echo FALLO: flutter analyze con errores o advertencias & set /a FALLOS+=1)
echo ===== flutter test ===== >> "%LOG%"
call flutter test >> "%LOG%" 2>&1 || (echo FALLO: flutter test & set /a FALLOS+=1)

echo [4/5] Compilando APK de depuracion...
echo ===== flutter build apk --debug ===== >> "%LOG%"
call flutter build apk --debug >> "%LOG%" 2>&1 || (echo FALLO: compilacion del APK & set /a FALLOS+=1 & popd & goto fin)

echo [5/5] Instalando en el telefono (conectado por USB con depuracion activada)...
echo ===== adb devices ===== >> "%LOG%"
adb devices -l >> "%LOG%" 2>&1
call flutter install --debug >> "%LOG%" 2>&1 || (echo FALLO: instalacion en el telefono & set /a FALLOS+=1)
popd

:fin
echo. >> "%LOG%"
echo Fallos: !FALLOS! >> "%LOG%"
echo.
echo Terminado con !FALLOS! fallo(s). Detalle en %LOG%
endlocal
