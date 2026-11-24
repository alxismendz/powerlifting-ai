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

## Estado (etapa 5, rama `etapa-5/refactor`)

| Componente | Estado |
|---|---|
| Núcleo `backend/core` separado de FastAPI y BD | Implementado; independencia comprobada por prueba |
| Pruebas del backend | 33 pasan + 1 `xfail` (P1) en Linux; **pendiente en Windows con Python 3.11** |
| Pose MediaPipe | Verificado con el modelo `full` en una imagen real; YOLO sin probar |
| Fases y conteo | Solo por velocidad e histéresis; umbrales sin calibrar |
| Reglas por ejercicio | Estructura con `kind` (reglamentario/biomecánico); **umbrales en `null` a propósito**; fuentes IPF sin verificar |
| Análisis de videos grabados | Pendiente (etapa 6) |
| App Flutter | `flutter analyze` y `flutter test` sin errores en Linux; **pendiente compilar e instalar en el Redmi 13** |
| Vista previa ML Kit | Solo esqueleto; no evalúa |

Verificación en Windows: `scripts\verify_windows.bat` (resultado en `logs\verificacion_windows.txt`).

## Documentación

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
