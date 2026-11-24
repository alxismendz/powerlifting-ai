@echo off
REM ============================================================
REM  Powerlifting AI - Instalar en el telefono (Android)
REM  Version 0.2 (cliente del servidor local + modo ML Kit)
REM
REM ============================================================
REM  Como usar este script:
REM    1) Copia toda esta carpeta a tu PC (donde ya tengas Flutter
REM       y Android Studio instalados, igual que con el proyecto
REM       original).
REM    2) Haz doble clic en este archivo (instalar_y_ejecutar.bat).
REM    3) Sigue las instrucciones que van apareciendo en pantalla.
REM ============================================================

cd /d %~dp0
setlocal
title Powerlifting AI - Instalador

echo ============================================================
echo   Powerlifting AI - Instalar en el telefono (Android)
echo ============================================================
echo.
echo Antes de continuar, prepara el telefono:
echo.
echo   1. Conecta tu telefono a la PC con un cable USB.
echo.
echo   2. En el telefono: Ajustes -^> Acerca del telefono -^> toca
echo      7 veces seguidas sobre "Numero de compilacion" (esto
echo      activa las "Opciones de desarrollador"; si ya lo hiciste
echo      antes, sigue al paso 3).
echo.
echo   3. Ajustes -^> Sistema -^> Opciones de desarrollador -^> activa
echo      el interruptor de "Depuracion por USB".
echo.
echo   4. Al conectar el cable aparecera en el telefono un mensaje
echo      "Permitir depuracion USB desde esta computadora" -^> toca
echo      "Permitir" (marca tambien "Permitir siempre" si aparece,
echo      para no repetir esto cada vez).
echo.
echo Cuando ya hayas hecho estos 4 pasos, presiona una tecla para
echo continuar.
pause >nul

echo.
echo [1/4] Verificando que Flutter este instalado y disponible...
where flutter >nul 2>nul
if errorlevel 1 (
    echo.
    echo ERROR: no se encontro el comando "flutter" en este equipo.
    echo Abre esta carpeta como proyecto en VS Code o Android Studio
    echo y ejecuta manualmente, en su terminal integrada:
    echo.
    echo     flutter pub get
    echo     flutter build apk --release
    echo     flutter install --release
    echo.
    pause
    exit /b 1
)
flutter --version

echo.
echo [2/4] Buscando el telefono conectado...
flutter devices
echo.
echo Revisa arriba: tu telefono (por ejemplo "Redmi 13") debe
echo aparecer en la lista con estado "device". Si dice
echo "unauthorized" o no aparece, revisa los 4 pasos de arriba y
echo vuelve a conectar el cable.
echo.
pause

echo.
echo [3/4] Descargando/actualizando las dependencias del proyecto...
call flutter pub get
if errorlevel 1 (
    echo.
    echo ERROR al ejecutar "flutter pub get". Revisa el mensaje de
    echo arriba (suele ser un problema de conexion a internet o de
    echo version de Flutter).
    pause
    exit /b 1
)

echo.
echo [4/4] Compilando la app (APK de release) e instalandola...
echo Esto puede tardar varios minutos la primera vez. No desconectes
echo el telefono mientras tanto.
call flutter build apk --release
if errorlevel 1 (
    echo.
    echo ERROR al compilar el APK. Revisa el mensaje de arriba.
    pause
    exit /b 1
)

call flutter install --release
if errorlevel 1 (
    echo.
    echo No se pudo instalar automaticamente en el telefono. Puedes
    echo instalarla a mano: el archivo instalable quedo en
    echo.
    echo     build\app\outputs\flutter-apk\app-release.apk
    echo.
    echo Copia ese archivo al telefono ^(por USB, o subiendolo a Drive
    echo / WhatsApp y descargandolo en el telefono^), abrelo desde el
    echo explorador de archivos del telefono y toca "Instalar". Si
    echo Android te avisa "instalar apps desconocidas", actívalo solo
    echo para esa app que estás usando para abrir el archivo.
    pause
    exit /b 1
)

echo.
echo ============================================================
echo  Listo. "Powerlifting AI" ya esta instalada en tu telefono.
echo  Búscala en el cajón de aplicaciones (no necesitas el cable
echo  ni la PC para abrirla de ahora en adelante).
echo.
echo  Como usarla la primera vez:
echo    - Inicie el servidor en la laptop (scripts\run_backend.bat).
echo    - Abra la app, toque "Buscar" o escriba la IP de la laptop,
echo      luego "Probar" y elija el ejercicio.
echo    - Acepte el permiso de camara e inicie la sesion.
echo    - Sin servidor: use "Modo local" (ML Kit en el telefono).
echo ============================================================
pause
