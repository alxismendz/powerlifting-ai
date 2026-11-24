# Guía de instalación y pruebas (Windows 11)

## 1. Requisitos

- **Python 3.11** (64 bits) desde python.org. Marque *Add python.exe to PATH*. MediaPipe aún no siempre publica ruedas para la versión más nueva de Python: 3.11 o 3.12 es lo más seguro.
- **Flutter** y **Android Studio** (ya instalados para el proyecto anterior).
- VS Code con las extensiones recomendadas (VS Code las sugiere al abrir la carpeta).
- Laptop y teléfono en **la misma red Wi-Fi**.

## 2. Abrir el proyecto

`Archivo → Abrir área de trabajo desde archivo… → Powerlifting_AI.code-workspace` (o abrir la carpeta `Powerlifting_AI`).

## 3. Backend

```bat
scripts\setup_backend.bat
```
Crea `backend\.venv`, instala dependencias, descarga el modelo MediaPipe (`models\pose\pose_landmarker_full.task`), copia `.env.example` a `.env` y ejecuta las pruebas.

Manual (equivalente):
```bat
py -3.11 -m venv backend\.venv
backend\.venv\Scripts\activate
pip install -r backend\requirements-dev.txt
python scripts\download_models.py
copy .env.example .env
cd backend && python -m pytest
```

En VS Code seleccione el intérprete `backend\.venv\Scripts\python.exe` (Ctrl+Shift+P → *Python: Select Interpreter*).

## 4. Firewall (una sola vez)

PowerShell **como administrador**:
```powershell
powershell -ExecutionPolicy Bypass -File scripts\allow_firewall.ps1
```
Y marque su Wi-Fi como **Privada** (Configuración → Red e Internet → Wi-Fi → su red → Tipo de perfil de red). Las reglas solo abren los puertos en redes privadas.

## 5. Ejecutar el servidor

```bat
scripts\run_backend.bat
```
o en VS Code: *Ejecutar y depurar → Backend: servidor (MediaPipe)*. La consola muestra:
```
Servidor listo. Escriba en el teléfono una de estas direcciones:
    192.168.1.20:8000
```
Si aparecen varias IP, use la del adaptador Wi-Fi (`ipconfig` → *Adaptador de LAN inalámbrica Wi-Fi* → *Dirección IPv4*). También: `python scripts\show_ip.py`.

Comprobar: abra `http://localhost:8000/docs` en el navegador de la laptop, y `http://IP:8000/api/v1/health` **en el navegador del teléfono** (si carga, la red y el firewall están bien).

## 6. Probar la pose sin el teléfono

```bat
backend\.venv\Scripts\activate
python scripts\test_stream_client.py          :: usa la cámara web de la laptop
```
Muestra una ventana con el esqueleto y en consola la latencia y los fps. `--video archivo.mp4` usa un video; `q` cierra.

Sin modelo descargado: inicie *Backend: servidor simulado (sin modelo)* y ejecute `python scripts\test_stream_client.py --synthetic --no-window`.

## 7. Cliente móvil

```bat
cd mobile
flutter pub get
flutter analyze
flutter test
flutter run
```
(o `instalar_y_ejecutar.bat` para instalar el APK). En la app: **Buscar** o escriba la IP → **Probar** → ejercicio → **Iniciar sesión con el servidor**. Debe ver el esqueleto sobre la imagen y en la barra superior los fps y la latencia.

## 8. Logs

- Servidor: consola y `logs\backend.log` (rotativo, 5 archivos de 2 MB).
- Teléfono: `flutter logs` o la consola de VS Code durante `flutter run`.
- Base de datos: `data\powerlifting.db` (se puede abrir con *DB Browser for SQLite*); también `GET /api/v1/sessions`.

## 9. Solución de problemas

| Síntoma | Causa probable | Solución |
|---|---|---|
| "Sin respuesta" al **Probar** | Firewall, Wi-Fi pública o redes distintas | Paso 4; abrir `/api/v1/health` desde el navegador del teléfono |
| **Buscar** no encuentra el servidor | La red bloquea broadcast (aislamiento de clientes) | Escriba la IP manualmente |
| "El modelo no está listo" | Falta el `.task` | `python scripts\download_models.py` |
| `pip install mediapipe` falla | Versión de Python no soportada | Usar Python 3.11 |
| Error de OpenCV / `cv2` duplicado | `opencv-python` y `opencv-contrib-python` a la vez | `pip uninstall opencv-python` (MediaPipe usa contrib) |
| Esqueleto girado 90° | El teléfono reporta otra orientación de sensor | Ajustes (ícono superior) → *Corrección de rotación* |
| Esqueleto espejado en cámara frontal | Igual | Use la cámara trasera o reporte el modelo de teléfono |
| fps bajos / latencia alta | Wi-Fi saturada o CPU ocupada | Resolución "Baja", calidad 50–60, fps máx. 10; modelo `lite` (`MEDIAPIPE_MODEL=pose/pose_landmarker_lite.task`) |
| "Conteo sin calibrar" | Umbrales en `null` (intencional) | Calibrar en `backend/app/exercises/*/config.yaml` |
| `flutter analyze` con errores | El código Dart no pudo compilarse donde se generó | Copiar el error exacto y corregir |
| Gradle se queda sin memoria | `-Xmx8G` en `gradle.properties` | Bajar a `-Xmx4G` |
