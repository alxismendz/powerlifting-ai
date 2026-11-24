# Powerlifting AI

Sistema de evaluación técnica de **sentadilla, press de banca y peso muerto** mediante visión artificial y estimación de pose humana.

- **Teléfono Android (Flutter):** cámara e interfaz gráfica.
- **Laptop Windows 11 (Python/FastAPI):** modelo de pose, análisis biomecánico, evaluación, sesiones.
- Comunicación por **Wi-Fi local** (WebSocket). Sin servicios de pago ni nube en esta etapa, pero con una arquitectura preparada para migrar a servidores.

```
Powerlifting_AI/
├── backend/                 Servidor Python (FastAPI)
│   ├── app/
│   │   ├── api/             HTTP, WebSocket y protocolo
│   │   ├── core/            Configuración (.env), seguridad, logs, red
│   │   ├── services/        Sesión de streaming, descubrimiento UDP
│   │   ├── vision/          Decodificación y rotación de fotogramas
│   │   ├── pose/            Motores de pose (MediaPipe, YOLO, simulado) + esqueleto canónico
│   │   ├── biomechanics/    Filtros, cinemática, fases y repeticiones
│   │   ├── exercises/       squat/ bench_press/ deadlift/ (analyzer.py + config.yaml)
│   │   ├── database/        SQLAlchemy (SQLite → PostgreSQL)
│   │   └── storage/         Archivos y grabación de datasets
│   ├── tests/               Pruebas automatizadas (pytest)
│   └── requirements*.txt
├── mobile/                  Cliente Flutter (basado en el v3)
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

## Estado (v0.2.0)

| Componente | Estado |
|---|---|
| Backend, API, WebSocket, descubrimiento | Implementado y probado (21 pruebas) |
| Pose MediaPipe / YOLO / simulado | Implementado (MediaPipe y YOLO pendientes de prueba con su modelo en la laptop) |
| Filtrado, ángulos, fases, conteo de repeticiones | Implementado; umbrales de conteo pendientes de calibrar |
| Reglas por ejercicio (IPF) | Estructura y fuentes listas; **umbrales en `null` a propósito** |
| Cliente Flutter: conexión, streaming, esqueleto, resumen | Implementado; **pendiente de compilar** con `flutter analyze` |
| Modo local ML Kit (v3) | Conservado |
| Persistencia de sesiones y etiquetas del entrenador | Implementado (SQLite) |

## Documentación

1. [Auditoría de los ZIP](docs/01_auditoria.md)
2. [Arquitectura y decisiones](docs/02_arquitectura.md)
3. [Protocolo de comunicación](docs/03_protocolo_comunicacion.md)
4. [Instalación y pruebas en Windows](docs/04_guia_instalacion_windows.md)
5. [Escalabilidad y nube](docs/05_escalabilidad_nube.md)
6. [Modelos de IA y entrenamiento](docs/06_modelos_y_entrenamiento.md)
