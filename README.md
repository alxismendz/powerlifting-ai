# Powerlifting AI

Sistema de evaluación técnica de **sentadilla, press de banca y peso muerto** mediante visión artificial y estimación de pose humana.

- **Teléfono Android (Flutter):** cámara e interfaz gráfica.
- **Laptop Windows 11 (Python/FastAPI):** modelo de pose, análisis biomecánico, evaluación, sesiones.
- Comunicación por **Wi-Fi local** (WebSocket). Sin servicios de pago ni nube en esta etapa, pero con una arquitectura preparada para migrar a servidores.

```
Powerlifting_AI/
├── backend/                 Servidor Python (FastAPI)
│   ├── core/                Núcleo de evaluación (sin FastAPI ni base de datos)
│   │   ├── vision/          Decodificación y rotación de fotogramas
│   │   ├── pose/            Motores de pose (MediaPipe, YOLO, simulado) + esqueleto canónico
│   │   ├── biomechanics/    Filtros, cinemática, fases y repeticiones
│   │   ├── evaluation/      Segmentación, reglas y contratos de extractores
│   │   ├── exercises/       squat/ bench_press/ deadlift/ (metrics.py + features.py + config.yaml)
│   │   └── pipeline.py      Cadena única por fotograma (vivo y video)
│   ├── app/                 Aplicación FastAPI que usa el núcleo
│   │   ├── api/             HTTP, WebSocket y protocolo
│   │   ├── core/            Configuración (.env), seguridad, logs, red
│   │   ├── services/        Sesión de streaming, descubrimiento UDP
│   │   ├── database/        SQLAlchemy (SQLite → PostgreSQL)
│   │   └── storage/         Archivos y grabación de datasets
│   ├── tests/               Pruebas automatizadas (pytest)
│   └── requirements*.txt
├── mobile/                  Cliente Flutter (sesión con el servidor + vista previa ML Kit)
├── models/                  Modelos descargados + registry.yaml
├── datasets/                Datos grabados (con consentimiento)
├── scripts/                 Instalación, ejecución, firewall, IP, cliente de prueba
├── infrastructure/          Docker y docker-compose
├── docs/                    Auditoría, arquitectura, protocolo, guía, nube, modelos
├── .env.example
└── Powerlifting_AI.code-workspace
```

## Inicio rápido (Windows)

```bat
scripts\setup_backend.bat          :: entorno, dependencias, modelo y pruebas
scripts\allow_firewall.ps1         :: (PowerShell como administrador, una vez)
scripts\run_backend.bat            :: inicia el servidor y muestra la IP
cd mobile && flutter pub get && flutter run
```

En la app: **Buscar** → **Probar** → elegir ejercicio → **Iniciar sesión con el servidor**.
Guía completa y solución de problemas: [docs/04_guia_instalacion_windows.md](docs/04_guia_instalacion_windows.md).

## Estado (etapa 5, rama `etapa-5/refactor`, verificación en Windows del 24/11/2026 y 26/11/2026)

| Componente | Estado |
|---|---|
| Núcleo `backend/core` separado de FastAPI y BD | Implementado; independencia comprobada por prueba |
| Pruebas del backend | Windows 11, Python 3.11.9 (`pytest -rA`, 26/11/2026): 33 aprobadas + 1 `xfailed` (P1) y 1 advertencia no bloqueante (Starlette/`httpx`); ruff sin observaciones. Usan el motor de pose simulado y el cliente de prueba de FastAPI, no el teléfono. En Linux también 33 aprobadas + 1 `xfailed` |
| Pose MediaPipe | Verificado con el modelo `full` en una imagen real; YOLO sin probar |
| Fases y conteo | Solo por velocidad e histéresis; umbrales sin calibrar |
| Reglas por ejercicio | Estructura con `kind` (reglamentario/biomecánico); **umbrales en `null` a propósito**; fuentes IPF sin verificar |
| Análisis de videos grabados | Pendiente (etapa 6) |
| App Flutter | Windows: `flutter analyze` sin errores (solo avisos informativos), `flutter test` 2 de 2, APK de depuración compilado e instalado en el Redmi 13 (Android 16); abre y permite navegar. Rediseño visual y ajustes responsivos aplicados |
| Sesión teléfono–laptop | **Pendiente de prueba manual**: conexión WebSocket real, captura remota y esqueleto del backend. La pose en tiempo real no está validada |
| Vista previa ML Kit | Solo esqueleto; no evalúa |

Verificación en Windows del 24/11/2026: realizada manualmente con comandos individuales (detalle
en [DEVELOPMENT_ROADMAP.md](DEVELOPMENT_ROADMAP.md)). `scripts\verify_windows.bat` reúne los
mismos pasos, pero no se usó en esa verificación.

## Documentación

- **[docs/MANUAL.md](docs/MANUAL.md) — manual completo del proyecto (estado actual, verificado / experimental / pendiente); empezar aquí**
- [ARCHITECTURE.md](ARCHITECTURE.md) — arquitectura vigente
- [TECHNICAL_DECISIONS.md](TECHNICAL_DECISIONS.md) — registro de decisiones
- [DEVELOPMENT_ROADMAP.md](DEVELOPMENT_ROADMAP.md) — etapas y criterios de salida

Documentos heredados de v0.2.0 (contexto histórico):

1. [Auditoría de los ZIP](docs/01_auditoria.md)
2. [Arquitectura y decisiones](docs/02_arquitectura.md)
3. [Protocolo de comunicación](docs/03_protocolo_comunicacion.md)
4. [Instalación y pruebas en Windows](docs/04_guia_instalacion_windows.md)
5. [Escalabilidad y nube](docs/05_escalabilidad_nube.md)
6. [Modelos de IA y entrenamiento](docs/06_modelos_y_entrenamiento.md)
