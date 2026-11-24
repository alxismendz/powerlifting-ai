# Etapa 2 — Arquitectura (v0.2.0)

> Documento histórico. La arquitectura vigente está en [ARCHITECTURE.md](../ARCHITECTURE.md): desde la etapa 5, `pose/`, `vision/`, `biomechanics/` y `exercises/` están en `backend/core/`.

## Vista general

```mermaid
flowchart LR
  subgraph Telefono["Teléfono Android (Flutter)"]
    CAM[Cámara<br/>camera / CameraX] --> JPG[NV21 → JPEG<br/>nativo Kotlin]
    JPG --> WSC[Cliente WebSocket<br/>control de flujo + reconexión]
    WSC --> UI[Interfaz: esqueleto,<br/>repeticiones, retroalimentación]
    LOCAL[Modo local ML Kit<br/>sin servidor] -.-> UI
  end
  subgraph Laptop["Laptop Windows 11 (Python)"]
    API[FastAPI<br/>HTTP + WebSocket] --> SS[StreamSession]
    SS --> DEC[vision: decodificar<br/>y girar]
    DEC --> POSE[pose: MediaPipe / YOLO / fake]
    POSE --> FIL[biomechanics: confianza +<br/>One Euro]
    FIL --> KIN[cinemática, fases,<br/>repeticiones]
    KIN --> EX[exercises: sentadilla,<br/>press, peso muerto]
    EX --> DB[(SQLite → PostgreSQL)]
    SS --> REC[storage: datasets]
  end
  WSC <-- "Wi-Fi local: ws://IP:8000/ws/v1/stream" --> API
  WSC -. "UDP 37020: descubrimiento" .-> API
```

## Separación por capas (requisito 2)

| # | Capa | Ubicación | Depende de |
|---|---|---|---|
| 1 | Interfaz móvil | `mobile/lib/pantallas`, `procesamiento/esqueleto_remoto.dart` | 2 |
| 2 | Comunicación | `mobile/lib/red`, `backend/app/api/protocol.py`, `ws_stream.py`, `services/discovery.py` | — |
| 3 | Backend y API | `backend/app/api`, `core` (configuración, seguridad, logs) | 4–8 |
| 4 | Motor de visión | `backend/app/vision` | OpenCV |
| 5 | Pose / landmarks | `backend/app/pose` (interfaz + motores + esqueleto canónico) | 4 |
| 6 | Análisis biomecánico | `backend/app/biomechanics` (filtros, cinemática, fases) | — |
| 7 | Módulos de ejercicio | `backend/app/exercises/{squat,bench_press,deadlift}` | 6 |
| 8 | Almacenamiento | `backend/app/database`, `backend/app/storage` | — |

`services/stream_session.py` orquesta 4→7 y **no conoce el WebSocket ni la base de datos**: la misma cadena puede usarse para analizar videos subidos, procesar por lotes o correr en la nube.

## Flujo de datos teléfono ↔ laptop

```mermaid
sequenceDiagram
  participant T as Teléfono
  participant S as Servidor
  T->>S: UDP broadcast "POWERLIFTING_AI_DISCOVER"
  S-->>T: {"port": 8000, "name": ...}
  T->>S: GET /api/v1/health
  S-->>T: estado y modelo listo
  T->>S: WS /ws/v1/stream  {"type":"start","exercise":"squat"}
  S-->>T: {"type":"ready","connections":[...]}
  loop Un fotograma en vuelo
    T->>S: binario [encabezado + JPEG]
    S-->>T: {"type":"pose", landmarks, métricas, fase, reps, retroalimentación}
  end
  T->>S: {"type":"stop"}
  S-->>T: {"type":"summary", ...}
```

## Decisiones tecnológicas y justificación

| Decisión | Alternativas evaluadas | Justificación |
|---|---|---|
| **Flutter** (se conserva) | Kotlin nativo, React Native | Ya existe código funcional de cámara y esqueleto; un solo código para Android y, a futuro, iOS. |
| **Python + FastAPI** | Flask, Django, Node | Ecosistema de IA (MediaPipe, PyTorch, OpenCV); FastAPI ofrece WebSocket nativo, validación con Pydantic y documentación OpenAPI automática (`/docs`). |
| **WebSocket con JPEG por fotograma** | Video H.264 por RTSP/WebRTC, HTTP POST por fotograma, enviar solo landmarks | Ver tabla siguiente. |
| **MediaPipe Pose Landmarker** como motor por defecto | YOLO-pose, OpenPose, RTMPose | Preentrenado, 33 puntos (misma topología que ML Kit), tiempo real en CPU, Apache-2.0. En Windows MediaPipe no usa GPU, pero no la necesita para una persona. |
| **YOLO-pose** como motor opcional | — | Usa la GTX 1650 (CUDA) y permite *fine-tuning* con datos propios. Licencia AGPL: valorar para uso comercial. |
| **Reglas declarativas en YAML** | Umbrales en el código | Los criterios técnicos se incorporan y validan progresivamente sin tocar código; cada regla cita su fuente (IPF). |
| **SQLite + SQLAlchemy** | PostgreSQL desde el inicio | Cero instalación en la laptop; cambiar a PostgreSQL es cambiar `DATABASE_URL`. |
| **One Euro filter** | Media móvil, Butterworth | Causal y adaptativo: suaviza en reposo sin retrasar los movimientos rápidos. |

### ¿Por qué JPEG por fotograma sobre WebSocket?

| Mecanismo | Latencia | Ancho de banda | Complejidad | Robustez |
|---|---|---|---|---|
| YUV crudo 720×480 a 15 fps | baja | ~62 Mbit/s (excesivo) | baja | mala en Wi-Fi |
| **JPEG calidad 70, 720×480, ≤15 fps** | **baja (un fotograma en vuelo)** | **~4–7 Mbit/s** | **baja** | **buena: cada fotograma es independiente** |
| H.264 (RTSP/WebRTC) | muy baja | ~2 Mbit/s | alta (códec, NAT, sincronización) | pérdidas afectan a varios fotogramas |
| Solo landmarks (pose en el teléfono) | muy baja | <0,1 Mbit/s | baja | buena, pero el modelo no corre en la laptop |

El control de flujo "un fotograma en vuelo" evita la acumulación de latencia: si la laptop tarda 50 ms, se procesan ~20 fps; si tarda 100 ms, ~10 fps, pero el esqueleto siempre corresponde al instante más reciente. Los parámetros (resolución, calidad, fps) son ajustables desde la app. H.264/WebRTC queda como mejora futura si se requiere más fps con menos ancho de banda.

## Plan de desarrollo

| Fase | Objetivo | Criterio para avanzar |
|---|---|---|
| **1 (este entregable)** | Backend, comunicación, pose y esqueleto en el teléfono | Prueba en Windows con teléfono real: latencia y fps medidos |
| 2 | Protocolo de captura (vista, distancia, iluminación) por ejercicio | Detección estable > 95 % de fotogramas |
| 3 | Calibrar umbrales de conteo y de cada regla con el entrenador | Concordancia (kappa, Bland-Altman) frente al criterio de referencia |
| 4 | Retroalimentación al usuario y resúmenes de sesión | Pruebas con usuarios (encuesta) |
| 5 | Modelos propios (opcional) con datos etiquetados | Mejora medible sobre las reglas |
| 6 | Preparación comercial: autenticación, TLS, nube | Ver `05_escalabilidad_nube.md` |
