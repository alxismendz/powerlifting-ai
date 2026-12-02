# Hoja de ruta de desarrollo

Cada etapa avanza solo cuando se cumple su criterio de salida y se verifica en el equipo del
autor (Windows 11, Python 3.11, Redmi 13). Los problemas P1–P24 son los del informe de
auditoría (24/11/2026). La sentadilla se completa primero; press de banca y peso muerto
entran después de validar los componentes compartidos.

| Etapa | Estado | Trabajo | Resuelve | Criterio de salida |
| --- | --- | --- | --- | --- |
| 1–4. Auditoría, diagnóstico, arquitectura, tecnologías | Terminada | Informe técnico aprobado | — | Aprobación del autor (24/11/2026) |
| 5. Refactorización y entorno local | En curso (verificación de entorno en Windows realizada el 24/11/2026; falta la prueba manual teléfono–laptop) | Repositorio Git con punto de restauración; núcleo `core`; evaluación en 4 componentes; retirar analizadores Dart; documentación | P15, P23, base de P1 | Pruebas del backend en Windows con Python 3.11; `flutter analyze`; APK compilado e instalado en el Redmi 13 |
| 6. Procesamiento de pose y análisis de video | En curso (rama `etapa-6/continuacion`, 01/12/2026: CLI de video, diagnóstico por sesión, lado con histéresis, grabación desde el teléfono; falta procesar videos piloto reales) | CLI de análisis de video con los tiempos del video; exportación de landmarks, métricas, fases, repeticiones y evaluaciones (JSON/CSV); video anotado; control de calidad de captura; lado fijo; marca de interpolado; primera sesión real teléfono–laptop | P2, P9, P10, P12, P16 | Videos piloto procesados de forma reproducible; tasa de detección, latencia y fps medidos |
| 7. Variables cinemáticas | Pendiente | Normalización; filtros vivo y fuera de línea; error angular frente a Kinovea; matriz MediaPipe vs. RTMPose con videos propios | P11, P17 | Error angular por variable y motor de pose elegido con datos |
| 8. Motor de evaluación (sentadilla) | Parcial (P1 corregido el 01/12/2026 con ventanas de posición inicial y final; faltan umbrales y calibración) | Fases completas (inicial, descenso, punto crítico, ascenso, final); características por fase; corrección de P1; reglas con tolerancia; calibración con conjunto separado | P1, P3, P6, P19 | Prueba `xfail` de P1 pasa; umbrales de sentadilla con fuente verificada |
| 9. Press de banca y peso muerto | Pendiente | Alineación cadera–hombro y fase de preparación en peso muerto; vista de press elegida en piloto; descarte del acercamiento y del desrack | P7, P8, P13, P14 | Pruebas de comportamiento y umbrales calibrados por ejercicio |
| 10. Pruebas, validación y documentación | Pendiente | Etiquetado del entrenador; métricas de concordancia (exactitud, sensibilidad, especificidad, kappa, ICC, Bland-Altman) en el conjunto de prueba; pruebas de rendimiento; interfaz con detalle por repetición e historial | P5, P20, P21, P22 | Resultados de validación reales documentados con sus limitaciones |

## Etapa 5: detalle

- [x] Repositorio Git: `main` y `original/v0.2.0` con la versión original; etiqueta `v0.2.0`.
- [x] Rama `etapa-5/refactor`.
- [x] Núcleo `backend/core` sin dependencias de FastAPI ni BD (prueba automática).
- [x] Evaluación separada: `MetricsExtractor`, `PhaseSegmenter`, `FeatureExtractor`, `RuleEngine`.
- [x] Reglas con `kind` (reglamentario / biomecánico); fuentes marcadas como no verificadas.
- [x] 21 pruebas originales conservadas; 12 nuevas; P1 como `xfail` estricto.
- [x] Analizadores Dart retirados; ML Kit como vista previa con aviso.
- [x] `flutter analyze` sin errores ni advertencias y `flutter test` en Linux (Flutter 3.50.1).
- [x] Verificación de entorno en Windows (24/11/2026), resultados abajo.
- [x] Instalación en el Redmi 13: la app abre y permite navegar por su interfaz.
- [x] Pruebas del backend en Windows con Python 3.11.9 (`pytest -rA`, 26/11/2026):
      33 aprobadas + 1 `xfailed` (P1).
- [ ] Prueba manual en el Redmi 13 de la sesión con el servidor: conexión WebSocket real
      teléfono–laptop, captura remota de cámara y visualización del esqueleto devuelto por el
      backend en el flujo completo.

### Verificación en Windows (24/11/2026 y 26/11/2026)

Verificación realizada manualmente, con comandos individuales, sobre el commit `50ce5bd`
(rama `etapa-5/refactor` con el rediseño de la interfaz). `scripts\verify_windows.bat` no se
usó en esta verificación. La ejecución definitiva de pytest es del 26/11/2026; el resto de
resultados de la tabla corresponde al 24/11/2026.

Entorno:

| Componente | Versión |
| --- | --- |
| Sistema operativo | Windows 11 |
| Python (entorno del backend) | 3.11.9 |
| Flutter / Dart | 3.50.1 / 3.14.0 |
| Android SDK | 36 |
| Teléfono | Redmi 13, Android 16 (API 36) |

Resultados:

| Verificación | Resultado |
| --- | --- |
| `pytest --collect-only -q` | 34 pruebas recolectadas (detalle abajo) |
| `.\.venv\Scripts\python.exe -m pytest -rA` (26/11/2026) | 33 aprobadas, 1 `xfailed`, 1 advertencia, en 7.34 s |
| ruff | Sin observaciones |
| `flutter pub get` | Correcto |
| `flutter analyze` | Sin errores; solo observaciones informativas |
| `flutter test` | 2 de 2 aprobadas |
| `flutter build apk --debug` | Compilación correcta |
| `flutter install --debug` | Instalación correcta en el Redmi 13 |
| Apertura de la app | Abre y permite navegar por la interfaz |

Pruebas recolectadas por archivo en Windows (Python 3.11.9):

| Archivo | Pruebas |
| --- | --- |
| `test_api_and_stream.py` | 4 |
| `test_core_structure.py` | 2 |
| `test_exercise_metrics.py` | 3 |
| `test_exercises.py` | 4 |
| `test_filters_and_phases.py` | 6 |
| `test_kinematics.py` | 7 |
| `test_known_issues.py` | 1 |
| `test_pipeline_and_vision.py` | 3 |
| `test_rules.py` | 4 |
| **Total** | **34** |

La salida de `pytest -rA` identifica individualmente las 33 pruebas aprobadas. La única
`XFAIL` es `tests/test_known_issues.py::test_squat_lockout_features_measure_real_lockout`, el
defecto conocido P1 (`xfail` estricto).

La advertencia registrada procede de Starlette y se refiere a `httpx` (usado por el cliente de
prueba de FastAPI). No es bloqueante: no hace fallar ninguna prueba. No se cambiaron
dependencias por ella.

Las pruebas se ejecutan con el motor de pose simulado (`POSE_BACKEND=fake`) y, en
`test_api_and_stream.py`, con el cliente de prueba de FastAPI (`TestClient`) en lugar del
teléfono. No sustituyen a la prueba real teléfono–laptop, que sigue pendiente.

Cambios incluidos en el commit `50ce5bd` durante la verificación:

- Rediseño visual y ajustes responsivos de la interfaz Flutter (`mobile/lib/main.dart`,
  `mobile/lib/pantallas/pantalla_conexion.dart`, `mobile/lib/pantallas/pantalla_modo_local.dart`,
  `mobile/lib/tema/paleta.dart`).
- Android Gradle Plugin actualizado de 9.1.0 a 9.1.1 para poder compilar con el entorno actual
  (`mobile/android/settings.gradle.kts`).

Lo que esta verificación **no** demuestra: la comunicación real teléfono–laptop por
WebSocket, la captura remota de cámara con el esqueleto del backend en el flujo completo y
la estimación de pose en tiempo real. Instalar y abrir la app no valida ninguna de ellas.

Los resultados de Linux registrados antes (33 aprobadas + 1 `xfailed` con Python 3.11.18 y
3.13; Flutter 3.50.1) son de otro entorno y no sustituyen a los de Windows.

## Tipos de prueba

| Tipo | Dónde | Estado |
| --- | --- | --- |
| Unitarias | `backend/tests/test_kinematics.py`, `test_filters_and_phases.py`, `test_rules.py`, `test_exercise_metrics.py` | Implementadas |
| Integración | `test_api_and_stream.py`, `test_pipeline_and_vision.py`, `test_exercises.py` | Implementadas (motor simulado) |
| Entorno (Windows) | Comandos individuales; `scripts\verify_windows.bat` disponible | Verificación manual el 24/11/2026; pytest definitivo el 26/11/2026 (ver arriba) |
| Estructura | `test_core_structure.py` | Implementada |
| Bloqueo inicial y final (antes P1) | `test_lockout_windows.py` | P1 corregido (01/12/2026) |
| Estabilidad de la señal (E3, E4) | `test_signal_stability.py` | Implementadas |
| Diagnóstico de sesión | `test_diagnostics.py`, `test_api_and_stream.py` | Implementadas |
| Análisis fuera de línea | `test_offline.py` (incluye la CLI) | Implementadas (motor simulado); verificada a mano con MediaPipe real |
| Rendimiento | `summary.diagnostics` de cada sesión real (fps, tiempos por etapa) | Medición disponible; falta sesión con la versión nueva |
| Captura | — | Etapa 6 |
| Estimación de pose (videos de referencia) | — | Etapas 6–7 |
| Experimentales de evaluación técnica | — | Etapa 10 |

Ninguna cifra de precisión del sistema se declarará sin las pruebas experimentales.
