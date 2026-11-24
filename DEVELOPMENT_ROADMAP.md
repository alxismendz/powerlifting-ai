# Hoja de ruta de desarrollo

Cada etapa avanza solo cuando se cumple su criterio de salida y se verifica en el equipo del
autor (Windows 11, Python 3.11, Redmi 13). Los problemas P1–P24 son los del informe de
auditoría (24/11/2026). La sentadilla se completa primero; press de banca y peso muerto
entran después de validar los componentes compartidos.

| Etapa | Estado | Trabajo | Resuelve | Criterio de salida |
| --- | --- | --- | --- | --- |
| 1–4. Auditoría, diagnóstico, arquitectura, tecnologías | Terminada | Informe técnico aprobado | — | Aprobación del autor (24/11/2026) |
| 5. Refactorización y entorno local | En curso | Repositorio Git con punto de restauración; núcleo `core`; evaluación en 4 componentes; retirar analizadores Dart; documentación | P15, P23, base de P1 | Pruebas del backend en Windows con Python 3.11; `flutter analyze`; APK compilado e instalado en el Redmi 13 |
| 6. Procesamiento de pose y análisis de video | Pendiente | CLI de análisis de video con los tiempos del video; exportación de landmarks, métricas, fases, repeticiones y evaluaciones (JSON/CSV); video anotado; control de calidad de captura; lado fijo; marca de interpolado; primera sesión real teléfono–laptop | P2, P9, P10, P12, P16 | Videos piloto procesados de forma reproducible; tasa de detección, latencia y fps medidos |
| 7. Variables cinemáticas | Pendiente | Normalización; filtros vivo y fuera de línea; error angular frente a Kinovea; matriz MediaPipe vs. RTMPose con videos propios | P11, P17 | Error angular por variable y motor de pose elegido con datos |
| 8. Motor de evaluación (sentadilla) | Pendiente | Fases completas (inicial, descenso, punto crítico, ascenso, final); características por fase; corrección de P1; reglas con tolerancia; calibración con conjunto separado | P1, P3, P6, P19 | Prueba `xfail` de P1 pasa; umbrales de sentadilla con fuente verificada |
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
- [ ] Verificación en Windows: `scripts\verify_windows.bat` (pytest con Python 3.11,
      `flutter analyze`, `flutter build apk`, instalación en el Redmi 13).
- [ ] Prueba manual en el Redmi 13: la app abre, conecta con la laptop y muestra el esqueleto.

## Tipos de prueba

| Tipo | Dónde | Estado |
| --- | --- | --- |
| Unitarias | `backend/tests/test_kinematics.py`, `test_filters_and_phases.py`, `test_rules.py`, `test_exercise_metrics.py` | Implementadas |
| Integración | `test_api_and_stream.py`, `test_pipeline_and_vision.py`, `test_exercises.py` | Implementadas (motor simulado) |
| Estructura | `test_core_structure.py` | Implementada |
| Defectos conocidos | `test_known_issues.py` (`xfail` estricto) | P1 |
| Rendimiento | — | Etapa 6 |
| Captura | — | Etapa 6 |
| Estimación de pose (videos de referencia) | — | Etapas 6–7 |
| Experimentales de evaluación técnica | — | Etapa 10 |

Ninguna cifra de precisión del sistema se declarará sin las pruebas experimentales.
