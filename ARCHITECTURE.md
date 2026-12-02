# Arquitectura de Powerlifting AI

Estado: etapa 5 (refactorización), con verificación de entorno en Windows del 24/11/2026.
Documento vivo: se actualiza con cada etapa.

El sistema es local y cliente–servidor: el teléfono Android captura y muestra; la laptop
Windows 11 estima la pose y evalúa la técnica. El componente central es el **núcleo de
evaluación** (`backend/core`), que no depende de FastAPI, de la red ni de la base de datos.

## Capas

```text
mobile/ (Flutter)              backend/app/ (FastAPI)              backend/core/ (núcleo)
┌──────────────────┐  WS/JPEG  ┌──────────────────────────┐        ┌──────────────────────────────┐
│ Cámara, envío,   │ ────────▶ │ api/ (HTTP, WebSocket)   │        │ vision/   decodificar, rotar │
│ esqueleto,       │ ◀──────── │ services/stream_session  │ ─────▶ │ pose/     PoseEstimator      │
│ resultados       │   JSON    │ database/, storage/      │        │ biomechanics/ filtros,       │
│ Vista previa     │           │ core/ (config .env)      │        │           cinemática, fases  │
│ ML Kit (sin      │           └──────────────────────────┘        │ evaluation/ segmentación,    │
│ evaluación)      │                                               │           reglas, contratos  │
└──────────────────┘           cli/ (etapa 6: análisis de video) ─▶│ exercises/ squat, bench,     │
                                                                   │           deadlift           │
                                                                   │ pipeline.py  FramePipeline   │
                                                                   └──────────────────────────────┘
```

Nota de nombres: `backend/app/core/` contiene la configuración de la aplicación (`.env`,
seguridad, logs); `backend/core/` es el núcleo de procesamiento. Son paquetes distintos.

## Cadena de procesamiento (`core/pipeline.py`)

| Paso | Módulo | Entrada → salida |
| --- | --- | --- |
| 1. Procesamiento de imagen | `core/vision/frame_decoder.py` | JPEG → RGB girado y limitado a `MAX_INPUT_SIDE` |
| 2. Estimación de pose | `core/pose/` (`PoseEstimator`) | RGB + tiempo (ms) → landmarks del esqueleto canónico |
| 3. Filtrado | `core/biomechanics/filters.py` | píxeles → puntos con control de confianza, retención y One Euro |
| 4. Métricas por fotograma | `core/exercises/<id>/metrics.py` (`MetricsExtractor`) | puntos → variables cinemáticas |
| 5. Segmentación | `core/evaluation/segmentation.py` (`PhaseSegmenter`) | señal → fase y repeticiones completas |
| 6. Características | `core/exercises/<id>/features.py` (`FeatureExtractor`) | repetición → características |
| 7. Reglas | `core/evaluation/rules.py` (`RuleEngine`) + `config.yaml` | características → cumple / no cumple / no evaluable / no configurado |

`core/exercises/base.py` (`ExerciseAnalyzer`) conecta los pasos 4 a 7. `FramePipeline` conecta
2 a 7 y recibe el **tiempo del fotograma** como entrada: así, el streaming en vivo (tiempo del
teléfono) y el análisis de video (tiempo del video) usan exactamente la misma cadena.

## Contratos que permiten sustituir piezas

| Contrato | Archivo | Qué permite |
| --- | --- | --- |
| `PoseEstimator.estimate(rgb, timestamp_ms) -> PoseResult` | `core/pose/base.py` | Cambiar MediaPipe por RTMPose o YOLO sin tocar la biomecánica |
| Esqueleto canónico (`JOINTS`, `MEDIAPIPE_INDEX`, `COCO_INDEX`) | `core/pose/skeleton.py` | Que el análisis use nombres, nunca índices de un modelo |
| `PoseConfig`, `SignalConfig` | `core/pose/factory.py`, `core/pipeline.py` | Usar el núcleo desde FastAPI, una CLI o un notebook de Colab |
| `MetricsExtractor`, `FeatureExtractor` | `core/evaluation/extractors.py` | Añadir o cambiar un ejercicio sin tocar el motor común |
| `RuleSpec` en YAML (con `kind` y `source`) | `core/exercises/<id>/config.yaml` | Incorporar criterios y umbrales sin tocar código |

La independencia del núcleo se comprueba automáticamente en `backend/tests/test_core_structure.py`.

## Comunicación teléfono–laptop

Sin cambios respecto a v0.2.0: WebSocket `/ws/v1/stream`, mensajes binarios
`[4 bytes longitud][encabezado JSON][JPEG]` y un solo fotograma en vuelo. Especificación en
[docs/03_protocolo_comunicacion.md](docs/03_protocolo_comunicacion.md). Verificado solo con
el cliente simulado de las pruebas automáticas; la conexión real teléfono–laptop está
pendiente (etapa 5, prueba manual).

## Persistencia

SQLite mediante SQLAlchemy (`backend/app/database`): usuarios, dispositivos, sesiones y
repeticiones con sus características, resultados de reglas y `reference_label` (juicio del
entrenador). Los landmarks pueden grabarse en `datasets/raw/<sesión>/landmarks.jsonl` solo con
consentimiento informado.

## Interfaz

- Sesión con el servidor: esqueleto, métricas, fase y resumen calculados por el backend.
- Vista previa local (ML Kit): solo esqueleto; no evalúa la técnica. La evaluación tiene una
  única fuente de verdad en el backend.

Estado de la app (24/11/2026): compila con `flutter build apk --debug` (Flutter 3.50.1,
Android SDK 36, Android Gradle Plugin 9.1.1) y se instaló en el Redmi 13 (Android 16), donde
abre y permite navegar. El commit `50ce5bd` incluye un rediseño visual con ajustes
responsivos de la interfaz. La sesión real con el servidor (WebSocket, captura remota y
esqueleto del backend) aún no se ha probado.

## Escalabilidad

El núcleo puede ejecutarse en Google Colab o en una GPU externa importando `backend/core` y
procesando los mismos videos; no se ha implementado ningún servicio en la nube
(ver [docs/05_escalabilidad_nube.md](docs/05_escalabilidad_nube.md)).

## Limitaciones conocidas (etapa 6, 01/12/2026)

Ver el detalle y la prioridad en el informe de auditoría (problemas P1–P24), en el
diagnóstico del 01/12/2026 (E1–E6) y en [DEVELOPMENT_ROADMAP.md](DEVELOPMENT_ROADMAP.md).
Las principales: umbrales en `null` (P3), fuentes normativas sin verificar (P4, E6) y
ausencia de videos piloto y de etiquetas del criterio de referencia. P1 (bloqueo medido en
el cruce del umbral) se corrigió con ventanas de posición inicial y final
(`core/biomechanics/phases.py`). El análisis fuera de línea está en `core/offline.py` y
`scripts/analyze_video.py`. Detalle de los cambios: [docs/07_etapa6_cambios.md](docs/07_etapa6_cambios.md).
