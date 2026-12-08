@echo off
REM Deja de publicar el servidor en internet (el servidor sigue funcionando en la Wi-Fi).
tailscale funnel --https=443 localhost:8000 off
tailscale funnel status
