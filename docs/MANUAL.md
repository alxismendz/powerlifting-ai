# Manual del proyecto Powerlifting AI

**Sistema de evaluación técnica de sentadilla, press de banca y peso muerto mediante visión
artificial y estimación de pose humana.**

| Dato | Valor |
|---|---|
| Fecha de este manual | 2026-12-02 |
| Commit base revisado | `b923402` de la rama `etapa-6/continuacion` (actualizado el 2026-12-02, 02:30 UTC) |
| Guía de operación de la laptop | [`docs/13_estado_y_guia_operacion.md`](13_estado_y_guia_operacion.md): rutas exactas, procesos y "Si algo falla" detallado |
| Repositorio | `github.com/alxismendz/powerlifting-ai` |
| Tipo de proyecto | Trabajo de grado, Universidad Técnica del Norte (UTN), Carrera de Telecomunicaciones |
| Autor | Alexis Daniel Méndez Rodríguez |
| Director | Ing. Jaime Roberto Michilena Calderón, MSc. |

> **Importante para quien lea este manual (persona o IA).** El repositorio cambia de forma
> continua. Este documento describe el estado en el commit indicado arriba. Antes de sacar
> conclusiones, compare con el estado actual:
>
> ```bash
> git fetch origin
> git log --oneline b923402..origin/etapa-6/continuacion   # cambios posteriores a este manual
> git diff --stat b923402 origin/etapa-6/continuacion
> ```
>
> **Si algo se rompe**, vaya directo a la sección [11.5 Si algo falla](#115-si-algo-falla-guía-de-recuperación).
>
> Si un dato de este manual contradice al código o a un documento más reciente, **manda el
> código** y, después, el documento más reciente de `docs/`.

---

## Índice

1. [Propósito y alcance académico](#1-propósito-y-alcance-académico)
2. [Cómo leer el estado: verificado, experimental, pendiente](#2-cómo-leer-el-estado-verificado-experimental-pendiente)
3. [Resumen del estado actual](#3-resumen-del-estado-actual)
4. [Arquitectura](#4-arquitectura)
5. [Mapa de carpetas y archivos clave](#5-mapa-de-carpetas-y-archivos-clave)
6. [Tecnologías elegidas y por qué](#6-tecnologías-elegidas-y-por-qué)
7. [Flujo de datos de extremo a extremo](#7-flujo-de-datos-de-extremo-a-extremo)
8. [Ejercicios, contadores y reglas (estado de los umbrales)](#8-ejercicios-contadores-y-reglas-estado-de-los-umbrales)
9. [Datasets y calibración](#9-datasets-y-calibración)
10. [Sesiones reales con el teléfono](#10-sesiones-reales-con-el-teléfono)
11. [Instalación y ejecución en Windows 11 y Redmi 13](#11-instalación-y-ejecución-en-windows-11-y-redmi-13) — incluye **[11.5 Si algo falla](#115-si-algo-falla-guía-de-recuperación)**
12. [Análisis de video sin conexión](#12-análisis-de-video-sin-conexión)
13. [Pruebas automatizadas](#13-pruebas-automatizadas)
14. [Ramas, pull requests y forma de trabajo con Git](#14-ramas-pull-requests-y-forma-de-trabajo-con-git)
15. [Limitaciones conocidas](#15-limitaciones-conocidas)
16. [Trabajo pendiente](#16-trabajo-pendiente)
17. [Reglas del proyecto (para cualquier colaborador o IA)](#17-reglas-del-proyecto-para-cualquier-colaborador-o-ia)
18. [Guía rápida para analizar el repositorio con una IA](#18-guía-rápida-para-analizar-el-repositorio-con-una-ia)
19. [Glosario](#19-glosario)

---

## 1. Propósito y alcance académico

Fuente: anteproyecto firmado (`MendezA_Anteproyecto_Final_Firmado.pdf`, 20/10/2026) y su
anexo de planificación (`MendezA_Anexo_firmado.pdf`). Los PDF no están en el repositorio:
están en los archivos del proyecto del autor.

### 1.1 Problema

Quien empieza en el entrenamiento de fuerza tiene dificultades para identificar sus
desviaciones técnicas sin un entrenador. La literatura revisada en el anteproyecto muestra
sistemas que analizan un solo ejercicio, que no fundamentan sus criterios en la normativa
oficial ni en la biomecánica, y que no se validan frente a un criterio de referencia.

### 1.2 Objetivo general

Desarrollar un sistema de evaluación técnica de sentadilla, press de banca y peso muerto,
mediante visión artificial y estimación de pose humana, que proporcione retroalimentación
sobre parámetros técnicos específicos y evaluar su contribución a la mejora de la
ejecución mediante pruebas comparativas y la percepción de los usuarios.

### 1.3 Objetivos específicos y actividades (anexo)

| Objetivo | Actividades del anexo | Peso |
|---|---|---|
| **OB.1** Fundamentar teóricamente la pose humana, las variables cinemáticas y los criterios técnicos de los tres ejercicios (literatura y normativa) | 1.1 Revisión de literatura · 1.2 Definir parámetros técnicos y variables medibles · 1.3 Requerimientos y criterios preliminares de validación | 20 % |
| **OB.2** Diseñar la arquitectura modular (captura, pose, puntos clave, análisis, retroalimentación) | 2.1 Matriz comparativa de alternativas (precisión, latencia, recursos, viabilidad) · 2.2 Arquitectura y flujo de datos · 2.3 Reglas de evaluación, protocolo de captura e interfaz | 20 % |
| **OB.3** Implementar y validar el sistema con variables cinemáticas y criterios por ejercicio, frente a un criterio de referencia | 3.1 Captura, pose y visualización de puntos · 3.2 Variables cinemáticas y módulos de evaluación de los tres ejercicios · 3.3 Integración y validación con métricas de desempeño y limitaciones | 60 % |

### 1.4 Parámetros técnicos previstos en el anteproyecto

| Ejercicio | Parámetros mencionados en el anteproyecto | Vista prevista |
|---|---|---|
| Sentadilla | Ángulo de rodilla; posición relativa cadera–rodilla (profundidad); ángulo del tronco si es viable | Lateral |
| Press de banca | Ángulo del codo en la posición final; simetría entre ambos brazos | Por definir en el piloto |
| Peso muerto | Ángulos de cadera y rodilla en el bloqueo; alineación cadera–hombro | Lateral |

El anteproyecto también contempla, si es viable, segmentar el movimiento en fases
(posición inicial, descenso, punto crítico, ascenso, posición final) con umbrales y reglas
interpretables.

### 1.5 Validación prevista

Comparar los resultados del sistema con la referencia de un entrenador o persona con
formación en powerlifting, sobre repeticiones grabadas en condiciones de captura definidas,
con métricas cuantitativas. Opcionalmente: observaciones antes y después de usar el sistema,
valoración del entrenador y encuesta breve. El número de participantes y repeticiones
**no está fijado** en el anteproyecto.

### 1.6 Fuera de alcance (anteproyecto)

- Diagnóstico médico, predicción de lesiones o detección de patologías.
- Sustituir el criterio de un entrenador calificado.
- Entrenar un modelo de pose desde cero.
- Ejercicios distintos de los tres levantamientos.
- Detectar todos los errores técnicos posibles.
- Funcionar en cualquier dispositivo, ángulo o entorno.
- Integración obligatoria con dispositivos vestibles.
- Publicación o distribución comercial.

El anteproyecto **no fija** la plataforma (local, nube o híbrida): queda a la evaluación de
alternativas. La decisión vigente es local (ver sección 6).

### 1.7 Normativa IPF

El anteproyecto cita el reglamento técnico de la IPF como referencia [1] **sin indicar la
edición**. La edición que se usará **no está confirmada**. Todas las citas de secciones del
reglamento que hay en el código (heredadas de v0.2.0, "Reglamento Técnico 2026, sec. …")
están marcadas como **no verificadas** y no deben presentarse como definitivas.

---

## 2. Cómo leer el estado: verificado, experimental, pendiente

En todo el proyecto se usan tres categorías y no deben mezclarse:

| Categoría | Significa | No significa |
|---|---|---|
| **Verificado** | Funcionó en las condiciones indicadas (equipo, fecha, commit), con evidencia en pruebas, logs, base de datos o grabaciones | Que su precisión esté validada |
| **Experimental** | Implementado y activado o medido con datos limitados (una persona, datasets públicos no IPF) | Que sea fiable ni generalizable |
| **Pendiente** | No implementado, no probado o sin datos para decidir | — |

Además, para los umbrales de las reglas existe `threshold_status`:

| `threshold_status` | Umbral activo (`threshold`) | Qué ve el usuario |
|---|---|---|
| `pendiente` | `null` | La regla devuelve `no_configurado`: no hay veredicto |
| `borrador` | valor provisional | Veredicto "Corregir" / "Mantener" con la etiqueta **"Umbral sin validar"** (hoy **9** reglas, decisión del autor del 02/12/2026) |
| `validado` | valor validado | Veredicto final (hoy **ninguna** regla) |

Aparte del umbral activo, cada regla tiene `draft_reference`: el valor calculado a partir de
una muestra de repeticiones (`docs/11`). En la app se llama **"Referencia muestral"** (línea
gris, "sin validar; no se usa para evaluar") y se muestra con su limitación
(`draft_reference_note`). Solo se dibuja cuando la regla **no** tiene umbral activo. Nombres
anteriores de la misma etiqueta: "borrador" (hasta `af77027`) y "umbral de muestreo"
(`af77027`, sustituido en `541a21e`).

---

## 3. Resumen del estado actual

Estado en `b923402` (2026-12-02, ~02:30 UTC).

### Verificado (funcionamiento)

| Elemento | Evidencia | Límite |
|---|---|---|
| Núcleo `backend/core` independiente de FastAPI y de la base de datos | Prueba automática `test_core_structure.py` | — |
| Pruebas del backend | 74 aprobadas en `5829fdf` (incluye `test_arm_wait.py`). `test_stream_end_to_end` es **inestable**: falló 1 vez en ~25 ejecuciones. En Windows: 33 + 1 `xfail` (26/11, etapa 5) | Usan la pose simulada (`POSE_BACKEND=fake`) |
| Pruebas de Flutter | 27 llamadas `test`/`testWidgets` en `mobile/test` (31 casos registrados en la última ejecución) | — |
| Servidor accesible por Wi-Fi desde el Redmi 13 | HTTP 200 a `/api/v1/health` desde el teléfono | Una red y un teléfono |
| Cadena cámara → WebSocket → pose → resumen | Sesiones reales del 01/12/2026 (p. ej. `65ec2011…`: 382 fotogramas recibidos y procesados) | APK debug |
| Detección de pose con MediaPipe `full` | `detection_rate` 82,5–94,0 % en las sesiones largas | Detectar no es medir con precisión |
| Grabación de landmarks (`landmarks.jsonl`) | Varias sesiones grabadas sin saltos de secuencia | Requiere consentimiento y `RECORD_LANDMARKS=true` |
| Diagnóstico por sesión (`summary.diagnostics`) | Guardado en la base de prueba | — |
| Análisis fuera de línea (video o `landmarks.jsonl`) | Pruebas con motor simulado; verificado a mano con MediaPipe real | Sin videos piloto procesados de forma sistemática |
| APK debug en el Redmi 13 | Instalado y abre (APK debug con SHA-256 `d9260d95…`, ícono nuevo de `87f5317`) | El APK **release** se cerraba al abrir (R8); hay correcciones en `proguard-rules.pro` pero el uso recomendado sigue siendo el debug |

### Experimental

| Elemento | Estado |
|---|---|
| Contador de **sentadilla** (rodilla, `high=160`, `low=140`) | Activado el 01/12/2026 a pedido del autor, `status: experimental`. Desde `8a58358` (02/12): **`high=150`, `low=140`, espera inicial `arm_s=2.0`**, **superó la prueba prospectiva** con un sujeto: 5 de 5 sesiones exactas, 25 de 25, error 0 (sección 8.1). Sigue siendo **experimental, no validado**. Antes, con 160 sin espera: 6 de 9 sesiones laterales de 5 exactas (41 contadas de 45) |
| Contador de **peso muerto** (cadera, `high=155`, `low=75`) | Activado el 01/12/2026, `status: experimental`; **sin pruebas con el teléfono** |
| Comprobación de vista lateral (`r ≤ 0,35`) | Definida con pocos datos; usada en el protocolo sin conexión, no en la app |
| Variables 2D (ángulos, profundidad relativa, inclinación del tronco) | Se calculan y se muestran; sin comparación con una referencia |
| **9 reglas con umbral activo sin validar** (`threshold_status: borrador`) | Emiten "Corregir"/"Mantener" con la etiqueta "Umbral sin validar". Dos sesiones laterales (02/12, 20:43 hora local): 39 de 40 evaluaciones "Mantener" |
| 4 reglas solo con referencia muestral | `squat_depth`, `bench_lockout`, `bench_pause`, `bench_symmetry`: línea gris, sin veredicto |
| Espera inicial del contador (`arm_s`) | Implementada (`5829fdf`) y activada en sentadilla (2,0 s) en `8a58358`; ver `docs/12` |
| Propuesta de mejora al final de la sesión | Compara repeticiones dentro de la misma sesión; no usa valores ideales |

### Pendiente

| Elemento | Estado |
|---|---|
| Contador de **press de banca** | Desactivado (`high`/`low` en `null`) |
| Validación de las **13 reglas técnicas** | **Ninguna validada.** 9 emiten veredictos sin validar; 4 siguen sin umbral (`no_configurado`) |
| Edición del Reglamento IPF | Por definir |
| Criterio de referencia (entrenador o juez) | Sin etiquetas |
| Validación con varias personas | Sin participantes (requiere consentimiento) |
| Precisión de ángulos, profundidad y tempo | Sin medición de referencia (p. ej. Kinovea) |
| Comparación MediaPipe vs. RTMPose | No realizada |

---

## 4. Arquitectura

Sistema local cliente–servidor. El teléfono captura y muestra; la laptop estima la pose y
evalúa. El componente central es el **núcleo de evaluación** (`backend/core`), que no
depende de la red, de FastAPI ni de la base de datos, para que el mismo código sirva en vivo,
con videos grabados y, más adelante, en Google Colab o en una GPU externa.

```text
 Redmi 13 (Flutter)                Laptop Windows 11 (Python)
┌──────────────────────┐  Wi-Fi   ┌──────────────────────────────┐     ┌────────────────────────────────┐
│ Cámara               │  WS      │ backend/app (FastAPI)         │     │ backend/core (núcleo)          │
│ Conversión a JPEG    │ ───────▶ │  api/ws_stream.py             │ ──▶ │ vision/   decodificar, rotar   │
│ Envío (1 en vuelo)   │          │  services/stream_session.py   │     │ pose/     PoseEstimator        │
│ Esqueleto y panel    │ ◀─────── │  services/diagnostics.py      │     │ biomechanics/ filtros,         │
│ Resultados, historial│  JSON    │  database/ (SQLite)           │     │           cinemática, fases    │
│ Vista previa ML Kit  │  HTTP    │  storage/ (landmarks.jsonl)   │     │ evaluation/ segmentación,      │
│ (no evalúa)          │          │  api/routes.py (REST)         │     │           reglas               │
└──────────────────────┘          └──────────────────────────────┘     │ exercises/ squat, bench_press, │
                                   scripts/analyze_video.py ──────────▶ │           deadlift             │
                                   (análisis sin conexión)             │ pipeline.py, offline.py        │
                                                                       └────────────────────────────────┘
```

**Nota de nombres:** `backend/app/core/` es la configuración de la aplicación (`.env`,
seguridad, logs, red). `backend/core/` es el núcleo de procesamiento. Son paquetes distintos.

### 4.1 Cadena de procesamiento por fotograma (`backend/core/pipeline.py`)

| Paso | Módulo | Entrada → salida |
|---|---|---|
| 1. Imagen | `core/vision/frame_decoder.py` | JPEG → RGB girado, lado máximo `MAX_INPUT_SIDE` |
| 2. Pose | `core/pose/` (`PoseEstimator`) | RGB + tiempo (ms) → landmarks del esqueleto canónico |
| 3. Filtrado | `core/biomechanics/filters.py` | Control de confianza, retención de puntos perdidos, filtro One Euro |
| 4. Métricas por fotograma | `core/exercises/<id>/metrics.py` | Puntos → variables cinemáticas (ángulos, posiciones normalizadas) |
| 5. Segmentación | `core/evaluation/segmentation.py` + `core/biomechanics/phases.py` | Señal → fase y repeticiones (histéresis + ventanas pre/post) |
| 6. Características | `core/exercises/<id>/features.py` | Repetición → características (p. ej. `knee_angle_start`) |
| 7. Reglas | `core/evaluation/rules.py` + `config.yaml` | Características → `cumple` / `no_cumple` / `no_evaluable` / `no_configurado` |

`FramePipeline` recibe el **tiempo del fotograma** como entrada: en vivo, el reloj del
teléfono; sin conexión, el tiempo del video. Así ambos caminos usan la misma cadena.

### 4.2 Contratos que permiten cambiar piezas

| Contrato | Archivo | Permite |
|---|---|---|
| `PoseEstimator.estimate(rgb, timestamp_ms) -> PoseResult` | `core/pose/base.py` | Cambiar MediaPipe por RTMPose o YOLO sin tocar la biomecánica |
| Esqueleto canónico (`JOINTS`, `MEDIAPIPE_INDEX`, `COCO_INDEX`) | `core/pose/skeleton.py` | El análisis usa nombres de articulaciones, nunca índices de un modelo |
| `PoseConfig`, `SignalConfig` | `core/pose/factory.py`, `core/pipeline.py` | Usar el núcleo desde FastAPI, una CLI o un notebook |
| `MetricsExtractor`, `FeatureExtractor` | `core/evaluation/extractors.py` | Añadir o cambiar un ejercicio sin tocar el motor común |
| `RuleSpec` en YAML | `core/exercises/<id>/config.yaml` | Cambiar criterios y umbrales sin tocar código |

### 4.3 Decisiones de arquitectura destacadas

El registro completo está en [`TECHNICAL_DECISIONS.md`](../TECHNICAL_DECISIONS.md) (D1–D23).
Las más importantes:

- **D1** Pose y evaluación en la laptop, no en el teléfono: una sola implementación de la evaluación.
- **D7** Núcleo independiente de FastAPI y de la base de datos.
- **D8** Evaluación en cuatro componentes (métricas, segmentación, características, reglas).
- **D9/D10** Reglas declarativas en YAML; ningún umbral sin fuente verificada y calibración (`null` = `no_configurado`).
- **D12** El análisis de video grabado es la vía principal de validación; el vivo es retroalimentación.
- **D13** La app no evalúa: ML Kit solo es vista previa.
- **D18** Sin servicios en la nube en esta etapa.
- **D21** Posición inicial y final medidas en ventanas de 1 s antes y después de la repetición (corrige el problema P1).

---

## 5. Mapa de carpetas y archivos clave

```text
powerlifting-ai/
├── README.md                     Inicio rápido (tabla de estado de la etapa 5, desactualizada en parte)
├── ARCHITECTURE.md               Arquitectura vigente
├── TECHNICAL_DECISIONS.md        Registro de decisiones D1–D23
├── DEVELOPMENT_ROADMAP.md        Etapas 1–10 y criterios de salida
├── .env.example                  Plantilla de configuración (copiar a backend/.env o raíz; nunca subir .env)
├── backend/
│   ├── app/                      Aplicación FastAPI
│   │   ├── main.py               Punto de entrada (python -m app.main)
│   │   ├── api/routes.py         REST: /api/v1/health, info, exercises, sessions, repetitions/{id}/reference
│   │   ├── api/ws_stream.py      WebSocket /ws/v1/stream
│   │   ├── api/protocol.py       Mensajes del protocolo v1
│   │   ├── core/config.py        Ajustes desde .env (pydantic-settings)
│   │   ├── core/security.py      API_TOKEN (cabecera X-API-Key o ?token=)
│   │   ├── services/stream_session.py  Sesión en vivo: cola, pipeline, resumen
│   │   ├── services/diagnostics.py     summary.diagnostics (fps, tiempos, rotación, visibilidad)
│   │   ├── services/discovery.py       Descubrimiento UDP (puerto 37020)
│   │   ├── database/             SQLAlchemy (usuarios, dispositivos, sesiones, repeticiones)
│   │   └── storage/files.py      datasets/raw/<sesión>/landmarks.jsonl
│   ├── core/                     NÚCLEO (sin FastAPI ni BD)
│   │   ├── vision/frame_decoder.py
│   │   ├── pose/                 base.py, factory.py, mediapipe_estimator.py, yolo_estimator.py, fake_estimator.py, skeleton.py
│   │   ├── biomechanics/         filters.py (One Euro), kinematics.py (ángulos, SideSelector, ReferenceLength), phases.py (RepetitionCounter)
│   │   ├── evaluation/           extractors.py, segmentation.py, rules.py (RuleSpec, threshold_status)
│   │   ├── exercises/            squat/, bench_press/, deadlift/ → metrics.py, features.py, config.yaml; base.py; registry.py
│   │   ├── calibration/          datasets.py, counter_search.py, metrics.py, penn_eval.py, cache.py
│   │   ├── pipeline.py           FramePipeline
│   │   └── offline.py            Análisis de video o de landmarks.jsonl
│   ├── tests/                    pytest (ver sección 13)
│   └── requirements*.txt         base, dev, gpu (opcional), calibration (opcional)
├── mobile/                       Cliente Flutter (Android)
│   ├── lib/main.dart
│   ├── lib/pantallas/            conexion, sesion_remota, resultados, historial, guia_metricas, modo_local
│   ├── lib/red/                  cliente_api.dart, cliente_stream.dart, cola_fotograma.dart, protocolo.dart
│   ├── lib/camara/               conversor_jpeg.dart, rotacion.dart
│   ├── lib/visualizacion/        gráficos, escalas de reglas, evaluacion_reglas, propuesta_mejora, registro_sesion
│   ├── lib/procesamiento/        ángulos, keypoints, esqueleto remoto, trayectorias
│   ├── lib/modelos/              detector_pose (ML Kit), sesion_registrada
│   ├── android/app/proguard-rules.pro  Reglas R8 para el APK release
│   └── test/                     Pruebas de Flutter
├── models/registry.yaml          Modelos de pose (MediaPipe full/lite/heavy, YOLO11n-pose); archivos en models/pose/ (no versionados)
├── datasets/                     Manifiesto e informes de datasets públicos; datos originales NO versionados
│   ├── external/manifest.json
│   ├── external/<dataset>/README.md, DOWNLOAD.json
│   └── reports/                  calibration_report.md y JSON de métricas
├── scripts/
│   ├── setup_backend.bat, run_backend.bat, verify_windows.bat, allow_firewall.ps1, show_ip.py
│   ├── download_models.py, test_stream_client.py
│   ├── analyze_video.py          CLI de análisis sin conexión
│   └── calibration/              descarga, extracción de landmarks, calibración, informe, umbrales borrador
├── infrastructure/               Docker opcional (no usado)
└── docs/
    ├── 01_auditoria.md … 06_modelos_y_entrenamiento.md   Heredados de v0.2.0 (contexto histórico)
    ├── 07_etapa6_cambios.md      Cambios E1–E6 y P1
    ├── 08_etapa7_datasets.md     Investigación de datasets y procedimiento de calibración
    ├── 09_protocolo_validacion_sentadilla.md  Protocolo v1 del contador (registro previo)
    ├── 10_demostracion_tecnica.md  Guía de demostración con estado verificado/experimental/pendiente
    ├── 11_umbrales_borrador.md   Valores muestrales de las 13 reglas; 9 activados sin validar (86d7eb6)
    ├── 12_espera_inicial_contador.md  Espera inicial arm_s y prueba sin conexión 150/155/160
    ├── 13_estado_y_guia_operacion.md  Estado, rutas de la laptop, operación y "Si algo falla"
    └── MANUAL.md                 Este documento
```

---

## 6. Tecnologías elegidas y por qué

| Capa | Tecnología | Motivo | Estado |
|---|---|---|---|
| Servidor | Python 3.11, FastAPI, Uvicorn, WebSocket | Ecosistema de IA; latencia acotada con un fotograma en vuelo | Vigente |
| Pose | MediaPipe Pose Landmarker `full` (33 puntos, Apache-2.0, CPU) | Verificado; incluye talón y punta del pie | Provisional (D4) |
| Alternativa a comparar | RTMPose (Apache-2.0, ONNX Runtime) | Actividad 2.1 del anexo | Pendiente (D5) |
| Opcional | YOLO11n-pose (Ultralytics, AGPL-3.0, GPU) | Ya existía en v0.2.0 | Código presente, sin uso (D6) |
| Filtro | One Euro en vivo (`min_cutoff=1.0`, `beta=0.05`) | Causal; reduce temblor | Provisional (D16) |
| Persistencia | SQLite con SQLAlchemy (migrable a PostgreSQL) | Local, sin servidor de BD | Vigente |
| Configuración | `.env` + pydantic-settings; reglas en YAML | Cambiar parámetros sin tocar código | Vigente |
| App | Flutter / Dart (paquete `powerlifting_ai_movil`), `camera`, `shared_preferences`, `google_mlkit_pose_detection` (solo vista previa) | Cámara y esqueleto ya funcionales en los borradores previos | Vigente (D2, D13) |
| Calibración | numpy, scipy (solo para Penn Action) | Métricas de conteo y de pose | Opcional |
| Pruebas | pytest, httpx, websockets, ruff; `flutter test`, `flutter analyze` | — | Vigente |

### Hardware del autor

| Equipo | Detalle registrado |
|---|---|
| Laptop | ASUS TUF Dash F15 (FX517ZM), Intel i7-12650H, 16 GB RAM, Windows 11 Pro 25H2 |
| GPU | Registro más reciente: Intel UHD + NVIDIA RTX 3060 Laptop (VRAM sin confirmar). Documentos anteriores (`TECHNICAL_DECISIONS.md`, `requirements-gpu.txt`) mencionan una GTX 1650 de 4 GB: **discrepancia sin resolver**. La GPU no se usa: MediaPipe corre en CPU |
| Teléfono | Xiaomi Redmi 13 (24049RN28L), 8/256 GB, Android 16, HyperOS |
| Herramientas | VS Code, Flutter 3.50.1 / Dart 3.14, Android SDK 36–37, Android Gradle Plugin 9.1.1 |

**Observación de rendimiento:** con la laptop en batería y el modo "Silent", la inferencia
del servidor se triplicó. Para sesiones y demostraciones, usar el cargador.

---

## 7. Flujo de datos de extremo a extremo

### 7.1 Sesión en vivo (teléfono ↔ laptop)

1. **Descubrimiento (opcional).** El teléfono envía `POWERLIFTING_AI_DISCOVER` por UDP
   broadcast al puerto 37020; el servidor responde con nombre, puerto y versión. Si la red
   bloquea el broadcast, se escribe la IP a mano.
2. **Comprobación HTTP.** `GET /api/v1/health` → `status: ok`, `model.ready: true`. (La ruta
   `/health` sin prefijo no existe.)
3. **Inicio de WebSocket** `ws://IP:8000/ws/v1/stream`: mensaje de texto
   `{"type":"start","protocol":1,"exercise":"squat","camera":"back","record":false,…}`.
4. **Listo.** El servidor responde `ready` con `session_id`, motor de pose, esqueleto,
   conexiones y estado del contador.
5. **Fotogramas (binario):** `[uint32 big-endian N][N bytes JSON {seq, ts, rotation, conv_ms?, rtt_ms?}][JPEG]`.
   Solo hay **un fotograma en vuelo**: el teléfono no envía otro hasta recibir la respuesta;
   la conversión del siguiente JPEG se solapa con el envío (cambio de rendimiento del 01/12).
6. **Procesamiento en la laptop:** decodificar → pose → filtrar → métricas → fase y
   repeticiones → características → reglas.
7. **Respuesta por fotograma (`type: pose`):** landmarks normalizados `[x, y, confianza,
   interpolado]`, métricas, fase, repeticiones, estado del contador, tiempos por etapa y,
   cuando termina una repetición, `completed_rep` con sus características y resultados de reglas.
8. **Fin de sesión:** resumen con `summary.diagnostics` (fps, tiempos, rotación, tamaño de
   JPEG, visibilidad por articulación, fotogramas perdidos) y ventana activa
   (`active_window`) de la serie. Se guarda en la base de datos.
9. **Grabación (opcional y con consentimiento):** si `RECORD_LANDMARKS=true` en el servidor
   **y** el ajuste "Grabar puntos clave de la sesión" está activo en la app, se escribe
   `datasets/raw/<sesión>/landmarks.jsonl`.
10. **Consulta posterior:** la app lista sesiones (`GET /api/v1/sessions`) y muestra el
    detalle, gráficas recortadas a la ventana activa, escalas de cada regla y la propuesta
    de mejora. `PUT /api/v1/repetitions/{id}/reference` guarda la etiqueta del entrenador
    (criterio de referencia), aún sin uso real.

Especificación completa: [`docs/03_protocolo_comunicacion.md`](03_protocolo_comunicacion.md).

### 7.2 Análisis sin conexión

Video (`.mp4`, …) o `landmarks.jsonl` → `core/offline.py` (misma cadena, con los tiempos del
video) → JSON/CSV de landmarks, métricas, fases, repeticiones y reglas en
`datasets/processed/<nombre>/`, y opcionalmente `annotated.mp4`. Ver sección 12.

### 7.3 Calibración con datasets públicos

Descarga (manifiesto con licencia y SHA-256) → extracción de landmarks con MediaPipe (caché)
→ evaluación de pose, filtros y contador → JSON en `datasets/reports/` → informe Markdown.
**Ningún script modifica `config.yaml`**: los valores se copian a mano, con su justificación.

---

## 8. Ejercicios, contadores y reglas (estado de los umbrales)

### 8.1 Contadores (segmentación de repeticiones)

El contador usa histéresis sobre una señal angular: una repetición se cierra al pasar de
`high` a `low` y volver (o al revés si `rest_high: false`), con duración mínima de 0,5 s.
Las ventanas `pre_window_s`/`post_window_s` (1 s) delimitan dónde buscar la posición inicial
y final reales. **Los umbrales del contador solo segmentan: no son criterios técnicos ni
reglas IPF.**

| Ejercicio | Señal | `high` / `low` | Estado | Evidencia (no es validación) |
|---|---|---|---|---|
| Sentadilla | Ángulo de rodilla | **150 / 140 + `arm_s: 2.0`** desde `8a58358` (antes 160 / 140 sin espera) | **Experimental** (activado 01/12/2026) | RepCount A, prueba de 18 videos: MAE 3,17, exacto 5/18, F1 0,54. Redmi 13, una persona: desarrollo 10/10, diagonal 4/5 (no superada), protocolo v1 de perfil 5/5; en vivo 6 de 9 sesiones laterales exactas |
| Peso muerto | Ángulo de cadera | 155 / 75 (`rest_high: false`) | **Experimental** (activado 01/12/2026) | MyDeadlift, prueba: 59/60 exactos, pero cada video tiene 1 sola repetición (un contador que diga siempre 1 obtendría lo mismo). Sin pruebas con el teléfono |
| Press de banca | Ángulo del codo | `null` / `null` | **Desactivado** | Borrador calculado en Penn Action (135/90), **no aplicado** |

El contador en vivo elige la rodilla por confianza con histéresis y **no comprueba** la vista
lateral: el teléfono debe estar de perfil.

#### Estudio del límite alto y espera inicial (02/12/2026)

1. **Límite alto 150 / 155 / 160 (reproducción sin conexión de 12 sesiones laterales,
   60 repeticiones reales):** 150 → 8/12 exactas, 66 contadas; 155 → 7/12, 64; 160 → 8/12,
   60. Mismo error total (10) en los tres: **no mejora; se quedó en 160**. Con 160 la
   reproducción coincide con lo contado en vivo. Bajar a 150 sin más cuenta los
   movimientos al colocarse.
2. **Espera inicial `arm_s`** (`b1d6a77`, `5829fdf`; [`docs/12_espera_inicial_contador.md`](12_espera_inicial_contador.md)):
   el contador solo se arma tras `arm_s` segundos seguidos con la rodilla en reposo
   (`>= high`); un fotograma sin señal reinicia la espera; `arm_s = 0` la desactiva. En las
   pruebas automáticas se desactiva salvo las marcadas `espera` (`conftest.py`).
3. **Prueba sin conexión (11 sesiones laterales de 5; se excluye `65ec2011` por total real
   dudoso):**

   | Variante | Exactas | Error total | Nota |
   |---|---|---|---|
   | 160 sin espera (vigente en `5829fdf`) | 8/11 | 6 | — |
   | 160 + 2 s (fijada **antes** de ver datos) | 7/11 | 11 | **No superada**: empeora `d8a91d77` (se arma a los 29,8 s) y `8eebca8d` |
   | **150 + 2 s** | **10/11** | **2** | **Exploratoria**: elegida viendo estos mismos datos |
   | 155 + 2 s | 9/11 | 3 | — |

   Ninguna variante corrige `4c34342f` (sentadillas poco profundas, detección baja).
4. **Decisión del autor (02/12/2026, 02:10 UTC):** instalar `high=150` + `arm_s=2.0` y
   evaluarlo con un **criterio fijado antes de grabar**: en **5 sesiones nuevas** de 5
   repeticiones, **al menos 4 exactas y error total ≤ 2**. Al grabar, quedarse ~3 s quieto
   de pie antes de empezar. **Instalado** en `8a58358` (servidor reiniciado). Cuentan las
   **primeras 5 sesiones laterales de 5 repeticiones grabadas después de las 21:11:35 hora
   local (02:11:35 UTC del 02/12)**.

   **Resultado (`9dd48f5`, registrado en `docs/12` y `docs/13`): superada.** Las 5 sesiones
   (`a83b64d3`, `f090d4d0`, `c3d28088`, `c57a1d42`, `f429f10f`) contaron **5 de 5 cada una:
   25 de 25, error total 0**. Una sesión extra fuera de la prueba (`b11e12f2`) también dio 5.
   Redacción correcta para la tesis: **"experimental; superó una prueba prospectiva con un
   sujeto"**, no "validado". Sigue faltando probarlo con otras personas, otras vistas y otros
   lugares, y comparar cada intervalo con el video (solo se comparó el total).
5. **Regla de inclusión de la muestra:** a partir de esa prueba, **toda grabación lateral de
   5 repeticiones entra en la muestra, salga bien o mal**; no se eligen sesiones después de
   ver los resultados. Las sesiones anteriores ya vistas son de desarrollo.

### 8.2 Las 13 reglas técnicas

Desde `86d7eb6` (02/12/2026, **decisión del autor**), 9 reglas tienen **umbral activo sin
validar** (`threshold` = valor muestral, `threshold_status: borrador`): la app muestra
"Corregir" o "Mantener" con la etiqueta **"Umbral sin validar"**. Las 4 marcadas con ⚠
siguen con `threshold: null` (`no_configurado`) y solo muestran la **referencia muestral**
(línea gris), porque como criterio inducirían a error. **Ninguna regla está validada.**

| # | Regla (`id`) | Característica | Comparador | `kind` | Valor muestral (estado) | Origen y limitación |
|---|---|---|---|---|---|---|
| 1 | `squat_depth` | `max_depth_offset` | `>` | reglamentario | 0,0 ⚠ (solo referencia) | Geométrico (cadera bajo rodilla); el p95 propio es −0,155: casi todas fallarían porque el centro articular no es el pliegue |
| 2 | `squat_lockout_start` | `knee_angle_start` | `>=` | reglamentario | 163° (**activo**, sin validar) | p5 de 30 repeticiones propias (Redmi 13), sin juez |
| 3 | `squat_lockout_end` | `knee_angle_end` | `>=` | reglamentario | 165° (**activo**, sin validar) | Ídem |
| 4 | `squat_no_downward_movement` | `ascent_reversal` | `<=` | reglamentario | 0,195 (**activo**, sin validar) | p95 (piso de ruido), 30 repeticiones propias |
| 5 | `squat_trunk_inclination` | `max_trunk_inclination` | `<=` | biomecánico | 50,9° (**activo**, sin validar) | p95 propio; no es un valor de la literatura |
| 6 | `bench_lockout` | `elbow_angle_end` | `>=` | reglamentario | 137° ⚠ (solo referencia) | p5 de 85 repeticiones de Penn Action; depende del contador experimental (high 135) |
| 7 | `bench_elbow_depth` | `max_elbow_below_shoulder` | `>=` | reglamentario (criterio IPF **sin confirmar**, E6) | 0,0 (**activo**, sin validar) | Geométrico (codo bajo hombro) |
| 8 | `bench_pause` | `pause_duration_s` | `>=` | reglamentario | 0,31 s ⚠ (solo referencia) | Mínimo detectable (2 intervalos a 6,46 FPS); no es la definición de pausa |
| 9 | `bench_symmetry` | `max_symmetry_index` | `<=` | biomecánico | 195,6 ⚠ (solo referencia) | p95 de 41 repeticiones de Penn Action; no discrimina (brazo oculto) |
| 10 | `deadlift_knee_lockout` | `knee_angle_at_lockout` | `>=` | reglamentario | 159° (**activo**, sin validar) | p5 de 188 repeticiones de MyDeadlift |
| 11 | `deadlift_hip_lockout` | `hip_angle_at_lockout` | `>=` | reglamentario | 168° (**activo**, sin validar) | Ídem |
| 12 | `deadlift_shoulders_back` | `shoulder_ahead_at_lockout` | `<=` | reglamentario | 0,0 (**activo**, sin validar) | Geométrico (hombro no delante de la barra) |
| 13 | `deadlift_no_downward_movement` | `ascent_reversal` | `<=` | reglamentario | 0,042 (**activo**, sin validar) | p95 de MyDeadlift; puede no servir a 6–8 FPS |

Resumen: 5 reglas de sentadilla, 4 de press de banca y 4 de peso muerto; **9 umbrales
activos sin validar** (4 de sentadilla, 1 de press de banca, 4 de peso muerto) y **4 solo
como referencia muestral**; 0 validados. `kind: reglamentario` indica la
**intención** de corresponder a una falta del reglamento IPF, pero las citas de sección no
están verificadas (`source: "IPF, edición por definir (referencia NO verificada; …)"`).

**Cómo leer los veredictos.** Los umbrales de sentadilla son percentiles de las propias
repeticiones del autor (p5 o p95): por construcción, ~5 % de repeticiones normales del
mismo autor dan "Corregir" (ej.: inclinación del tronco 52,5° frente a 50,9° en una de las
sesiones del 02/12). Que la técnica del autor pase **no valida** los umbrales; los bloqueos
del autor miden ~161–163°, cerca de 163/165. Los de peso muerto salen de MyDeadlift y no se
han probado con el teléfono.

Detalle de cómo se calcularon los borradores y qué falta para convertirlos en umbrales:
[`docs/11_umbrales_borrador.md`](11_umbrales_borrador.md) y
`scripts/calibration/draft_rule_thresholds.py`.

### 8.3 Qué falta para que un umbral pase a validado

1. Confirmar la edición del Reglamento IPF y clasificar cada regla (reglamentaria o biomecánica).
2. Repeticiones revisadas por una persona cualificada (juez o entrenador), con fallos reales.
3. Un protocolo fijado antes de grabar, con varias personas (con consentimiento) y sesiones nuevas.
4. Para la profundidad: un margen entre el centro articular estimado y el pliegue de la cadera, medido contra una referencia.

### 8.4 Cómo se añade o cambia una regla

Editar `backend/core/exercises/<id>/config.yaml`. Campos de `RuleSpec`: `id`, `description`,
`feature`, `comparator` (`>`, `>=`, `<`, `<=`), `threshold`, `threshold_status`
(`pendiente`/`borrador`/`validado`), `draft_reference`, `draft_reference_note`, `kind`,
`source`, `feedback_fail`, `feedback_pass`. Un umbral con valor y sin estado se trata como
`borrador`, nunca como validado. La característica (`feature`) debe existir en
`features.py` del ejercicio.

---

## 9. Datasets y calibración

Investigación y procedimiento: [`docs/08_etapa7_datasets.md`](08_etapa7_datasets.md).
Resultados: [`datasets/reports/calibration_report.md`](../datasets/reports/calibration_report.md).
Los datos originales **no** se suben al repositorio.

| Dataset | Contenido útil | Licencia | Uso en el proyecto |
|---|---|---|---|
| **RepCount A** (TransRAC, CVPR 2022) | Videos de YouTube con conteo e inicio/fin de cada ciclo; incluye sentadilla | Uso académico, sin licencia explícita; descarga manual | Calibrar el contador de sentadilla (117 clips de calibración, 18 de prueba). Mejor par 160/140; MAE 3,17 en prueba |
| **MyDeadlift** (Mendeley, DOI 10.17632/w5prmmxyt9.1) | 191 videos laterales de peso muerto, 7 sujetos, etiquetas de técnica | CC BY 4.0 | Contador de peso muerto (división por sujeto) y umbrales de muestreo de 4 reglas (188 repeticiones) |
| **Penn Action** (UPenn, ICCV 2013) | 13 articulaciones anotadas a mano; clases `squat` y `bench_press` | Sin licencia publicada; citar | Exactitud de MediaPipe y filtro One Euro; borrador del contador y reglas de press de banca |
| Fitness-AQA, Turner et al. 2026, Kaggle, OpenPowerlifting | — | Varias / no verificadas | Solo referencia o descartados |

Resultados de MediaPipe `full` frente a Penn Action (371 secuencias): detección 0,916,
PCK@0,2 0,796, error medio del ángulo de rodilla 16,2°, cadera 18,6°, codo 22,6°; mejor en
sentadilla (PCK 0,903) que en press de banca (0,606). Estos errores comparan con un
anotador 2D, no con el ángulo anatómico real.

Filtro One Euro: el mejor par de la búsqueda fue `min_cutoff=5.0`, `beta=0.5` (en el borde de
la rejilla), con una mejora del error de 0,9 % en sentadilla, nula en press de banca y más
temblor; se **mantiene** `1.0`/`0.05` (ver `docs/08`).

**Ningún dataset revisado contiene levantamientos de competición IPF con decisiones de
jueces**, ni un dataset de press de banca con repeticiones anotadas.

### Datos propios

Grabaciones del autor con el Redmi 13 (una sola persona, de perfil), en la laptop en
`datasets\raw\<sesión>\landmarks.jsonl` de la copia de trabajo de la etapa 6. No se suben al
repositorio. 30 repeticiones de 5 sesiones se usaron para los borradores de sentadilla; por
eso **esas sesiones ya no sirven para validar**.

---

## 10. Sesiones reales con el teléfono

Registro resumido (una persona: el autor). El "total real" lo comunicó el autor; no hay video
anotado por tiempos. **Nada de esto es una validación.**

| Sesión | Fecha | Condición | Resultado | Uso |
|---|---|---|---|---|
| `f082de35…` | 01/12 | 5 de frente + 5 de perfil | 160/140 sin conexión: 10/10 | Desarrollo |
| `8f0a36b5…` | 01/12 | 5 en diagonal | 4/5 (no superada) | Pasa a desarrollo |
| `d8a91d77…` | 01/12 | 5 de perfil, protocolo v1 (`docs/09`) | 5/5, vista lateral válida (r = 0,135) | Única prueba del protocolo v1, ya usada |
| `65ec2011…` | 01/12 | Rendimiento | 8,14 FPS; 382 fotogramas | Rendimiento |
| 3 sesiones con el contador en vivo | 01/12 tarde | Contador experimental | Contaron 5, 5 y 6 (total real no registrado) | Demostración |
| `1b4aea4e…`, `181451f3…`, `1b8593b3…` | 02/12 | Perfil, contador en vivo | 5/5, 6/5 y 5/5 | Desarrollo; `181451f3` con una repetición falsa de ~36 s |
| `4c34342f…`, `34445d60…` | 02/12 (20:27 y 20:28 hora local) | Perfil, contador en vivo | 3/5 y 2/5 | Desarrollo; 20:27 con sentadillas poco profundas y peor detección |
| `76f7c38c…`, `8eebca8d…` | 02/12 | Perfil, contador en vivo | 5/5 y 5/5 | Desarrollo |
| 2 sesiones de las 20:43 (hora local) | 02/12 | Perfil, 9 umbrales activos | 5/5 y 5/5; 39 de 40 evaluaciones "Mantener"; 7,9 FPS en la primera | El único "Corregir": tronco 52,5° (rep. 3) |
| `65ec2011…` | 01/12 | Primera sesión con la app nueva | Los tres límites cuentan 9 | **Excluida**: total real dudoso |
| `a83b64d3…`, `f090d4d0…`, `c3d28088…`, `c57a1d42…`, `f429f10f…` | 02/12 (después de 21:11:35 hora local) | Perfil, `high=150` + espera 2 s | 5/5 en las cinco (25 de 25) | **Prueba prospectiva superada** (sección 8.1) |
| `b11e12f2…` | 02/12 | Ídem, fuera de la prueba | 5/5 | Adicional |

**Contador en vivo antes del cambio a 150 + 2 s:** 6 de 9 sesiones laterales de 5
exactas (41 contadas de 45 reales). Todas son de desarrollo: se vieron antes de fijar el
criterio de la sección 8.1.

Rendimiento observado: entre 4,5 y 8 FPS según la sesión. El cuello de botella es la
conversión a JPEG en el teléfono (55–126 ms); la inferencia en la laptop tarda ~14 ms
enchufada y en modo "Performance" (en batería/"Silent" se triplica). Falta confirmar si el
panel en vivo plegado explica las sesiones más rápidas. Hay retraso visual del esqueleto en movimientos rápidos. Con
estos FPS, no se puede afirmar que bastan para medir profundidad o tempo.

---

## 11. Instalación y ejecución en Windows 11 y Redmi 13

Guía detallada: [`docs/04_guia_instalacion_windows.md`](04_guia_instalacion_windows.md) y
lista previa a la demostración en [`docs/10_demostracion_tecnica.md`](10_demostracion_tecnica.md).

### 11.1 Requisitos

- Windows 11, Python 3.11 (3.12 también se admite según `requirements.txt`), Git.
- Flutter 3.50.x con Android SDK, `adb` y el teléfono con depuración USB activada.
- Laptop y teléfono en **la misma red Wi-Fi**, sin aislamiento de clientes, con el perfil
  **Privada** en Windows.

### 11.2 Servidor (laptop)

```bat
git clone https://github.com/alxismendz/powerlifting-ai.git
cd powerlifting-ai
git checkout etapa-6/continuacion

scripts\setup_backend.bat        :: crea backend\.venv, instala dependencias, descarga el modelo y ejecuta pruebas
:: PowerShell como administrador, una sola vez:
::   scripts\allow_firewall.ps1   (TCP 8000 y UDP 37020 en redes privadas)
copy .env.example backend\.env   :: ajustar valores; NO subir .env a Git
scripts\run_backend.bat          :: inicia el servidor y muestra la IP
```

Ajustes relevantes del `.env` (ver `.env.example`; aquí no se copian valores reales):

| Variable | Uso |
|---|---|
| `HOST`, `PORT` | `0.0.0.0` y `8000` para aceptar conexiones de la Wi-Fi |
| `API_TOKEN` | Vacío = sin autenticación (solo red privada de confianza). Con valor: cabecera `X-API-Key`; el WebSocket lo recibe en la URL y podría quedar en logs |
| `POSE_BACKEND` | `mediapipe` (por defecto), `yolo` (GPU, opcional) o `fake` (pruebas) |
| `DATABASE_URL` | Para pruebas y demostraciones, usar una base **de prueba**, nunca la original |
| `RECORD_LANDMARKS` | `true` solo con consentimiento informado |

Comprobar: abrir `http://<IP>:8000/api/v1/health` en el navegador del teléfono →
`status: ok`, `model.ready: true`. Documentación interactiva: `http://<IP>:8000/docs`.

### 11.3 App (Redmi 13)

```bat
cd mobile
flutter pub get
flutter analyze
flutter test
flutter build apk --debug
adb install -r build\app\outputs\flutter-apk\app-debug.apk   :: -r conserva los datos; no desinstalar
```

O `mobile\instalar_y_ejecutar.bat`. **Usar el APK debug.** El APK release se cerraba al
abrir porque R8 eliminaba constructores de Room, ML Kit y WorkManager; hay reglas en
`proguard-rules.pro` (commits `5c2bb87`, `6265911`) pero el release no se ha adoptado para
las demostraciones.

En la app: **Buscar servidor** (o escribir la IP actual de la laptop y el puerto 8000) →
**Probar conexión** ("Conectado" solo confirma HTTP) → elegir ejercicio → **Iniciar sesión
con el servidor**. Colocar el teléfono fijo y **de perfil**, con todo el cuerpo y los pies
visibles; elegir la cámara antes de empezar.

### 11.4 Problemas frecuentes

| Síntoma | Causa probable |
|---|---|
| El teléfono no ve el servidor | Otra red, perfil Público, firewall, IP de WSL o de un adaptador virtual, o la IP cambió |
| "Buscar servidor" no encuentra nada | La red bloquea el broadcast UDP: escribir la IP |
| `/health` da 404 | La ruta correcta es `/api/v1/health` |
| FPS muy bajos | Laptop en batería o modo "Silent"; conectar el cargador |
| Conteo 0 o extraño | Contador desactivado (press de banca), vista no lateral, cuerpo cortado o cambio de cámara durante la serie |
| La app se cierra al abrir | Se instaló el APK release; usar el debug |

### 11.5 Si algo falla (guía de recuperación)

Esta sección sirve para retomar el trabajo si se pierde una sesión de trabajo asistida, se
cae el servidor o una versión nueva no funciona. **Principio: volver al último estado que
funcionó, con cambios reversibles, y registrar qué se hizo.**

#### Dónde está cada cosa

| Elemento | Ubicación |
|---|---|
| Código | GitHub `alxismendz/powerlifting-ai`, rama `etapa-6/continuacion` (no `main`) |
| Copia que ejecuta el servidor | Laptop: `C:\Users\dania\Desktop\tesis\powerlifting-ai-etapa6` (worktree en HEAD separado; contiene `datasets\raw\` con las grabaciones y los datasets descargados) |
| Copia principal del autor | `C:\Users\dania\Desktop\tesis\powerlifting-ai`: **tiene cambios sin commit del autor; no tocarla** |
| Base de datos de prueba | `data\pruebas_etapa6.db` en el worktree (la base original no se usa en pruebas) |
| Grabaciones de landmarks | `datasets\raw\<sesión>\landmarks.jsonl` en el worktree. **No están en Git**: respaldarlas |
| Documentos del proyecto (tesis, anteproyecto, capturas, este manual) | Archivos del proyecto del autor; copia del manual en `manual/MANUAL.md` |

#### Servidor

1. **Comprobar:** `http://<IP Wi-Fi actual>:8000/api/v1/health` → `status: ok`, `model.ready: true`.
   La IP puede cambiar: `python scripts\show_ip.py` o la que muestra `run_backend.bat`.
2. **Reiniciar:** cerrar la ventana del servidor (Ctrl+C) o terminar su proceso de Python, y
   volver a lanzar `python -m app.main` desde `powerlifting-ai-etapa6\backend`, con el Python
   del entorno `powerlifting-ai\backend\.venv` (el worktree no tiene `.venv` propio; los pasos
   exactos y los logs están en `docs/13`). Configuración usada en las pruebas del 01–02/12:
   `DATABASE_URL` → base de prueba, `RECORD_LANDMARKS=true`, `API_TOKEN` vacío (sin autenticación).
   No copie valores del `.env` a documentos ni commits.
3. **Cambiar de versión:** en el worktree, `git fetch origin` y `git checkout --detach <commit>`,
   y **después reiniciar**. Los `config.yaml` se leen al arrancar: un servidor antiguo con
   archivos nuevos puede fallar (p. ej. un `RuleSpec` anterior rechaza `draft_reference`).
   Nunca mover el worktree a otro commit sin reiniciar.
4. **Volver atrás:** `git checkout --detach <último commit que funcionó>` + reinicio. Los
   commits de referencia están en la sección 14 y en `git log`.
5. **Rendimiento bajo:** laptop enchufada y en modo "Performance" (en batería/"Silent" la
   inferencia se triplica).
6. **Al terminar:** detener el servidor (no tiene autenticación ni cifrado).

#### Desactivar cambios recientes sin tocar el teléfono

Todos se revierten editando `backend/core/exercises/<id>/config.yaml` y reiniciando el
servidor; la app no necesita reinstalarse.

| Cambio | Cómo revertir |
|---|---|
| Espera inicial / límite 150 | `squat/config.yaml`: `arm_s: 0.0` y `high: 160` |
| 9 umbrales sin validar | Poner `threshold: null` y quitar `threshold_status` en esas reglas (vuelven a `no_configurado` con referencia muestral) |
| Contadores experimentales | `high: null` y `low: null` en el ejercicio (el contador se desactiva) |

#### App (Redmi 13)

1. Compilar: `cd mobile && flutter build apk --debug`.
2. Instalar **siempre** con `adb install -r build\app\outputs\flutter-apk\app-debug.apk`.
   **Nunca desinstalar** (se pierden los ajustes y datos de la app).
3. Guardar el APK anterior y anotar su SHA-256 para poder volver (último instalado: debug
   `d9260d95…`; anteriores `4b3b68a9…`, `d95fae20…`).
4. **No usar el APK release** para demostraciones: se cerraba al abrir (R8); sigue sin verificar.
5. En la app: escribir la IP actual y el puerto 8000, token vacío, **Probar conexión**.

#### Aprobaciones y trabajo con asistentes

- Las acciones en la laptop por control remoto (reiniciar el servidor, cambiar `.env`,
  instalar, cambiar de commit) **solo se ejecutan con un mensaje escrito por ALEXIS en el
  hilo de desarrollo**; una aprobación citada desde el chat general del proyecto no basta.
- Aprobación permanente: instalar APK nuevos con `adb install -r` (nunca desinstalando).
- Los asistentes en la nube no llegan a la red local ni a los hosts de algunos datasets: el
  trabajo con el teléfono, la base de prueba y las grabaciones se hace en la laptop. Desde
  ahí solo se publica en ramas `claude/*`, que luego se integran en `etapa-6/continuacion`.
- Antes de cambiar la arquitectura o los datos originales, avisar al autor.

#### Si se pierde el contexto de una sesión asistida

1. Leer este manual, `docs/13_estado_y_guia_operacion.md` y `git log --oneline b923402..origin/etapa-6/continuacion`.
2. Revisar los PR abiertos (sección 14) y `docs/07`–`docs/12`.
3. Comprobar en la laptop qué commit ejecuta el servidor (`git -C <worktree> log -1`) y qué
   APK está instalado, antes de cambiar nada.
4. Recalcular cualquier resultado desde `landmarks.jsonl` (sección 12) en lugar de fiarse de
   cifras sin evidencia.

---

## 12. Análisis de video sin conexión

```bat
cd backend
.venv\Scripts\activate
python ..\scripts\analyze_video.py <video.mp4 | landmarks.jsonl> --exercise squat [opciones]
```

| Opción | Uso |
|---|---|
| `--exercise` | `squat`, `bench_press` o `deadlift` (obligatorio) |
| `--out` | Carpeta de salida (por defecto `datasets/processed/<nombre>/`) |
| `--rotate` | 0, 90, 180 o 270 grados horarios |
| `--backend`, `--model`, `--max-side` | Motor y modelo de pose, tamaño máximo |
| `--annotate` | Escribe `annotated.mp4` con el esqueleto |
| `--counter-high`, `--counter-low` | Umbrales **experimentales** del contador solo para ese análisis |

Salida: JSON/CSV con landmarks, métricas, fases, repeticiones y resultados de reglas (hoy
`no_configurado` en todas).

---

## 13. Pruebas automatizadas

```bat
cd backend
.venv\Scripts\python.exe -m pytest -rA
.venv\Scripts\python.exe -m ruff check .
cd ..\mobile
flutter analyze
flutter test
```

| Archivo (`backend/tests/`) | Funciones de prueba | Qué cubre |
|---|---|---|
| `test_api_and_stream.py` | 5 | REST y WebSocket con `TestClient` |
| `test_calibration.py` | 16 | Cargadores de datasets, búsqueda del contador, métricas |
| `test_core_structure.py` | 2 | El núcleo no importa FastAPI ni la BD |
| `test_diagnostics.py` | 2 | `summary.diagnostics` |
| `test_exercise_metrics.py` | 3 | Métricas por ejercicio |
| `test_exercises.py` | 6 | Analizadores de ejercicio |
| `test_filters_and_phases.py` | 6 | One Euro, fases, contador |
| `test_kinematics.py` | 7 | Ángulos y geometría |
| `test_lockout_windows.py` | 5 | Ventanas de posición inicial y final (corrección de P1) |
| `test_offline.py` | 4 | Análisis sin conexión y CLI |
| `test_pipeline_and_vision.py` | 3 | Cadena y decodificación |
| `test_rules.py` | 6 | Motor de reglas, `threshold_status` |
| `test_signal_stability.py` | 4 | `SideSelector` y `ReferenceLength` (E3, E4) |
| `test_arm_wait.py` | 5 | Espera inicial del contador (`arm_s`, marca `espera`) |
| **Total** | **74 funciones** | 74 aprobadas en `5829fdf` |

Flutter (`mobile/test/`): `cola_fotograma_test.dart`, `protocolo_test.dart`,
`sesion_registrada_test.dart`, `visualizacion_test.dart`.

Las pruebas del backend usan el motor simulado: **no sustituyen** a las pruebas con el
teléfono ni miden la precisión. `scripts\verify_windows.bat` reúne los pasos de verificación
en Windows.

---

## 14. Ramas, pull requests y forma de trabajo con Git

| Rama | Contenido | Estado |
|---|---|---|
| `main` | Solo el commit inicial del repositorio | No contiene el código; no sobrescribir |
| `etapa-5/refactor` | Refactorización: núcleo `core`, evaluación en 4 componentes (head `63a97e1`) | Base de la etapa 6 |
| **`etapa-6/continuacion`** | **Rama de trabajo principal** (head `b923402` el 02/12/2026) | Activa |
| `contador/umbrales-y-espera` | Contador, umbrales y espera inicial (antes `claude/project-thread-v1hi4h`) | Integrada en `etapa-6/continuacion` |
| `calibracion/repcount` | Calibración del contador con RepCount A (antes `…-jhae0p`) | Integrada |
| `calibracion/datasets-publicos` | Informes de Penn Action y MyDeadlift (antes `…-op0aoh`) | Integrada |
| `ui/visualizaciones` | Visualizaciones de la app, PR #2–#4 (antes `…-z58pnh`) | Integrada |
| `docs/manual` | Este manual, PR #6 (antes `claude/project-thread-160ajd`, PR #5) | Abierta |

Las ramas se renombraron el 02/12/2026 a nombres descriptivos; los PR #2–#5 muestran los
nombres antiguos. Las sesiones asistidas pueden crear ramas `claude/*` temporales que se
renombran o integran después.

| PR | Dirección | Estado |
|---|---|---|
| #1 | `etapa-6/continuacion` → `etapa-5/refactor` — Etapa 6: corrección de señal, bloqueo real, análisis de video e historial | Abierto, pendiente de revisión del autor |
| #2 | UI: visualizaciones de retroalimentación técnica | Fusionado en `etapa-6/continuacion` (01/12) |
| #3 | UI: panel plegable, avisos de medición, recorte a la serie | Fusionado (01/12) |
| #4 | UI: referencia borrador como línea gris, sin veredicto | Fusionado (01/12) |
| #5 | Primera versión de este manual | Cerrado al renombrar su rama (sin fusionar); sustituido por #6 |
| #6 | Este manual (`docs/manual` → `etapa-6/continuacion`) | Abierto |

Commits de referencia en `etapa-6/continuacion` (útiles para volver atrás):

| Commit | Qué marca |
|---|---|
| `1cae989` | Contadores de sentadilla y peso muerto activados como experimentales |
| `e234a58` | UI con referencias grises; 13 reglas sin umbral activo |
| `af77027` | 13 referencias registradas ("umbral de muestreo") |
| `541a21e` | Etiqueta "Referencia muestral" |
| `87f5317` | Ícono nuevo de la app (PAI, adaptable) |
| `86d7eb6` | 9 umbrales activos sin validar (decisión del autor) |
| `5829fdf` | Espera inicial `arm_s` implementada, desactivada (`arm_s: 0.0`, `high: 160`) |
| `8a58358` / `c930f62` | Sentadilla con `high: 150` + `arm_s: 2.0`; guía `docs/13` |
| `b923402` | Resultado de la prueba prospectiva: 5/5 sesiones exactas, error 0 |

La versión original v0.2.0 (ZIP del autor) es el punto de partida histórico; la auditoría
(`docs/01_auditoria.md`) registra sus problemas P1–P24.

Convenciones: commits lógicos con prefijo (`feat`, `fix`, `docs`, `chore`, `perf`, `test`) y
ámbito (`rules`, `mobile`, `counter`, `ws`, `android`…). Nunca subir `.env`, bases de datos,
modelos, datos de datasets ni grabaciones de personas.

---

## 15. Limitaciones conocidas

1. **Ninguna regla está validada**: 9 emiten veredictos con umbrales muestrales sin validar (sacados de las propias repeticiones del autor o de MyDeadlift); 4 no tienen umbral.
2. **Edición del Reglamento IPF por definir**; citas de sección sin verificar. La regla de codos en press de banca podría no existir en el reglamento (E6).
3. **Una sola persona** en todos los datos propios; las repeticiones no son independientes.
4. **Sin criterio de referencia** (entrenador o juez) ni etiquetas.
5. **Ángulos 2D** dependientes de la vista y de la perspectiva; el centro articular estimado no es el pliegue de la cadera (afecta a la profundidad).
6. **Errores angulares de MediaPipe** de 15–23° frente a anotaciones 2D de Penn Action.
7. **FPS bajos (4,5–8)**: pueden no bastar para detectar pausas, rebotes o movimientos descendentes breves.
8. **Contadores experimentales**: sentadilla con pocos datos propios; peso muerto sin pruebas con el teléfono; press de banca desactivado.
9. **Press de banca**: vista sin definir; ningún dataset con repeticiones anotadas.
10. **Sin autenticación ni cifrado** en la configuración de desarrollo (`API_TOKEN` vacío, HTTP/WS).
11. **APK release** no adoptado; se usa el debug.
12. **Variables 3D** (`z`) no se graban; la rodilla "más cercana" se aproxima por confianza.
13. **Bloqueo de sentadilla medido dos veces:** el bloqueo final de una repetición y el inicial de la siguiente usan el mismo momento de reposo, así que `squat_lockout_end` y `squat_lockout_start` de repeticiones consecutivas no son independientes.
14. **Prueba inestable:** `test_stream_end_to_end` falló 1 vez en ~25 ejecuciones; causa sin identificar.
15. Documentos raíz (`README.md`, partes de `ARCHITECTURE.md` y `DEVELOPMENT_ROADMAP.md`) conservan tablas de estado de la etapa 5; para el estado actual valen `docs/07`–`docs/13` y este manual.

---

## 16. Trabajo pendiente

Ordenado según la hoja de ruta ([`DEVELOPMENT_ROADMAP.md`](../DEVELOPMENT_ROADMAP.md)).

| Etapa | Pendiente |
|---|---|
| 6. Pose y video | Procesar videos piloto de forma reproducible; medir detección, latencia y FPS; probar reconexión Wi-Fi, cambio de cámara, sesión sin USB y contadores `phone_lost_frames`/`phone_stale_dropped_frames` con el servidor actual |
| 7. Variables cinemáticas | Error angular frente a Kinovea; matriz MediaPipe vs. RTMPose con videos propios; revisar filtro One Euro |
| 8. Motor (sentadilla) | Fases completas; umbrales con fuente verificada; protocolo v1.1 con tamaño de muestra y varias personas |
| 9. Press de banca y peso muerto | Vista del press de banca; alineación cadera–hombro y preparación en peso muerto; descartar acercamiento y desrack; pruebas con el teléfono |
| 10. Validación | Etiquetado del entrenador; exactitud, sensibilidad, especificidad, kappa, ICC, Bland-Altman; encuesta de percepción; resultados con sus limitaciones |

Información que debe aportar el autor: edición del Reglamento IPF, marco teórico (Cap. II)
con los criterios biomecánicos, entrenador o juez disponible, número de participantes y
consentimientos, fecha de presentación.

---

## 17. Reglas del proyecto (para cualquier colaborador o IA)

1. **El núcleo es el motor de evaluación**, no la interfaz ni el contador de repeticiones.
2. **No inventar umbrales, criterios IPF ni resultados.** Un umbral sin fuente verificada y sin calibración queda en `null`.
3. **No asumir una edición del Reglamento IPF.**
4. **Separar siempre** lo verificado, lo experimental y lo pendiente; "funciona" no es "está validado".
5. **Local primero**: sin servicios en la nube en esta etapa; la arquitectura debe permitir migrar después.
6. **Trabajar por etapas** y verificar en el equipo del autor (Windows 11 + Redmi 13) antes de avanzar.
7. **Avisar al autor antes** de cambiar la arquitectura o los datos originales; usar bases de datos de prueba.
8. **Git**: no sobrescribir `main`; commits lógicos; sin secretos (`.env`), datos personales ni grabaciones.
9. **Instalar APK** con `adb install -r`, nunca desinstalando la app (se perderían los datos).
10. **Redacción académica**: llamarlo "sistema", no "aplicación móvil"; entregables en español.
11. **Datos de personas** solo con consentimiento informado.

---

## 18. Guía rápida para analizar el repositorio con una IA

Orden de lectura recomendado:

1. Este manual (`docs/MANUAL.md`).
2. `git log --oneline b923402..origin/etapa-6/continuacion` para ver qué cambió después, y `docs/13` para operar la laptop.
3. `backend/core/pipeline.py` → `backend/core/exercises/base.py` → `backend/core/exercises/squat/{metrics,features}.py` y `config.yaml`.
4. `backend/core/biomechanics/phases.py` (contador y ventanas) y `backend/core/evaluation/rules.py` (motor de reglas).
5. `backend/app/api/ws_stream.py` y `backend/app/services/stream_session.py` (vivo).
6. `mobile/lib/red/cliente_stream.dart` y `mobile/lib/pantallas/pantalla_sesion_remota.dart` (cliente).
7. `docs/09`, `docs/10`, `docs/11` y `datasets/reports/calibration_report.md` (evidencia y estado).

Preguntas útiles para la IA:

- "¿Qué reglas tienen `threshold` distinto de `null` en los `config.yaml` actuales?" (respuesta esperada en `b923402`: las 9 de la sección 8.2, todas con `threshold_status: borrador`).
- "¿Qué cambió en los contadores o en las reglas desde `b923402`?"
- "¿Qué afirmaciones de los documentos no están respaldadas por una prueba, un log o un commit?"
- "¿Qué falta para cumplir el OB.3 (validación frente a un criterio de referencia)?"

Comandos de consulta rápidos:

```bash
grep -rn "threshold:" backend/core/exercises/*/config.yaml
grep -rn "status: experimental" backend/core/exercises/*/config.yaml
grep -rn "draft_reference:" backend/core/exercises/*/config.yaml
```

---

## 19. Glosario

| Término | Significado |
|---|---|
| Landmark / punto clave | Posición estimada de una articulación (x, y normalizados, confianza, interpolado) |
| Esqueleto canónico | Nombres de articulaciones comunes a todos los modelos de pose |
| One Euro | Filtro adaptativo que suaviza el temblor sin añadir mucho retraso |
| Histéresis | Dos umbrales (`high`, `low`) para no contar oscilaciones como repeticiones |
| `pre_window_s` / `post_window_s` | Ventanas antes y después de la repetición donde se busca la posición inicial y final |
| `threshold_status` | Madurez del umbral: `pendiente`, `borrador`, `validado` |
| `draft_reference` | "Referencia muestral" en la app: valor obtenido de una muestra; se dibuja (línea gris) solo cuando la regla no tiene umbral activo; no decide |
| "Umbral sin validar" | Etiqueta de un veredicto con `threshold_status: borrador` |
| `arm_s` | Espera inicial del contador: segundos seguidos en reposo antes de empezar a contar |
| `no_configurado` | Resultado de una regla sin umbral |
| `no_evaluable` | La regla tiene umbral pero faltan datos para calcular la característica |
| `kind` | `reglamentario` (intención de falta IPF) o `biomecanico` (parámetro complementario) |
| Vista lateral válida | Mediana de r = ancho de hombros / longitud del torso ≤ 0,35 (protocolo v1) |
| MAE, OBO, F1 | Error absoluto medio del conteo; proporción con error ≤ 1; F1 de intervalos |
| PCK@0,2 | Proporción de puntos dentro del 20 % del tamaño de referencia |
| P1–P24, E1–E6 | Problemas de la auditoría (24/11/2026) y del diagnóstico de la etapa 6 (01/12/2026) |
