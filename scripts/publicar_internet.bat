@echo off
REM Publica el servidor del sistema (puerto 8000) en internet con Tailscale Funnel,
REM para que los deportistas se conecten desde datos móviles u otras redes.
REM Requisitos: Tailscale instalado y con sesión iniciada (ver docs\19).
REM Por seguridad, se niega a publicar si las cuentas no están activas.
setlocal
cd /d "%~dp0.."
findstr /R /C:"^AUTH_MODE=users" .env >nul 2>&1
if errorlevel 1 (
  echo [ERROR] En .env falta AUTH_MODE=users. Sin cuentas, cualquiera con la direccion podria usar el servidor.
  exit /b 1
)
where tailscale >nul 2>&1
if errorlevel 1 (
  echo [ERROR] Tailscale no esta instalado. Ver docs\19_internet_correo_e_iphone.md
  exit /b 1
)
tailscale funnel --bg --https=443 localhost:8000
if errorlevel 1 exit /b 1
echo.
echo Direccion publica (copiela para compilar la app con --dart-define=URL_PUBLICA=...):
tailscale funnel status
endlocal
