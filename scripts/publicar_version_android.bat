@echo off
REM ============================================================
REM  Powerlifting AI - Publicar una version nueva de la app Android
REM
REM  Las apps instaladas revisan GitHub al abrirse y ofrecen
REM  "Actualizar" cuando encuentran una version mas nueva.
REM
REM  Antes de ejecutarlo:
REM    1) Sube el numero en mobile\pubspec.yaml, linea "version:".
REM       Ejemplo: 0.3.0+3  ->  0.3.1+4  (los dos numeros suben).
REM    2) Compila SIEMPRE en esta misma laptop: Android solo acepta
REM       la actualizacion si va firmada con la misma clave
REM       (%USERPROFILE%\.android\debug.keystore). Guarda una copia
REM       de ese archivo; si se pierde, todos deben reinstalar.
REM
REM  Uso:  scripts\publicar_version_android.bat
REM ============================================================
REM  --no-tree-shake-icons: el Control inteligente de aplicaciones de
REM  Windows bloquea font-subset.exe de Flutter (APK ~130 KB mas grande).
setlocal
cd /d %~dp0..

for /f "tokens=2" %%v in ('findstr /b "version:" mobile\pubspec.yaml') do set COMPLETA=%%v
for /f "tokens=1 delims=+" %%v in ("%COMPLETA%") do set VERSION=%%v
if "%VERSION%"=="" (
    echo No se pudo leer la version de mobile\pubspec.yaml
    exit /b 1
)
set ETIQUETA=android-v%VERSION%
set APK=dist\powerlifting-ai-%ETIQUETA%.apk

if "%URL_PUBLICA%"=="" set URL_PUBLICA=https://alexis.taila3947e.ts.net
echo Version: %COMPLETA%   Etiqueta: %ETIQUETA%
echo Direccion de internet compilada: %URL_PUBLICA%
echo.

pushd mobile
call flutter pub get || (popd & exit /b 1)
call flutter build apk --release --target-platform android-arm64 --no-tree-shake-icons --dart-define=URL_PUBLICA=%URL_PUBLICA% || (popd & exit /b 1)
popd

if not exist dist mkdir dist
copy /y mobile\build\app\outputs\flutter-apk\app-release.apk %APK% >nul || exit /b 1
echo APK listo: %APK%
echo.

where gh >nul 2>nul
if errorlevel 1 goto manual
call gh release create %ETIQUETA% %APK% --title "Powerlifting AI - App Android v%VERSION%" --notes "Version %COMPLETA%. Las apps instaladas la ofrecen al abrirse." || goto manual
echo.
echo Publicada. Las apps la ofreceran la proxima vez que se abran.
exit /b 0

:manual
echo Publicala a mano (2 minutos):
echo   1. Abre https://github.com/alxismendz/powerlifting-ai/releases/new
echo   2. Etiqueta: %ETIQUETA%
echo   3. Arrastra el archivo %APK%
echo   4. Toca "Publish release"
start "" "https://github.com/alxismendz/powerlifting-ai/releases/new?tag=%ETIQUETA%"
exit /b 0
