# Decisiones técnicas

Registro de decisiones (formato breve tipo ADR). Cada entrada indica su estado:
**vigente**, **provisional** (pendiente de datos experimentales) o **sustituida**.
Las decisiones heredadas de v0.2.0 se revisaron en la auditoría del 24/11/2026.

| # | Decisión | Estado | Justificación | Revisar cuando |
| --- | --- | --- | --- | --- |
| D1 | Procesar la pose y la evaluación en la laptop (Python), no en el teléfono | Vigente (heredada) | Ecosistema de IA, GPU disponible, una sola implementación de la evaluación; el anteproyecto deja abierta la plataforma | — |
| D2 | Flutter para la app Android | Vigente (heredada) | Código de cámara y esqueleto ya funcional; el proyecto no es una app móvil desde el punto de vista académico | — |
| D3 | FastAPI + WebSocket con JPEG por fotograma y un fotograma en vuelo | Vigente (heredada) | Simple, latencia acotada, suficiente para retroalimentación en vivo | Si la latencia medida en la etapa 6 no es aceptable |
| D4 | MediaPipe Pose Landmarker `full` como motor inicial | Provisional | Verificado con el modelo incluido; 33 puntos con talón y punta del pie; Apache-2.0; CPU | Tras la matriz comparativa con RTMPose (etapa 7) |
| D5 | RTMPose como único modelo alternativo a comparar | Provisional | Actividad 2.1 del anexo; Apache-2.0; ONNX Runtime con CPU o la GTX 1650. No se añaden más modelos sin necesidad | Etapa 7 |
| D6 | YOLO-pose se conserva como código opcional, sin instalar | Vigente | Ya existía; licencia AGPL-3.0; no forma parte de la comparación inicial | Solo si RTMPose y MediaPipe fallan |
| D7 | Núcleo `backend/core` independiente de FastAPI y BD | Vigente (etapa 5) | Misma cadena para vivo, video y Colab; requisito del usuario y del OB.2 | — |
| D8 | Evaluación en cuatro componentes: métricas, segmentación, características, reglas | Vigente (etapa 5) | Cada pieza se prueba y valida por separado; el defecto P1 queda aislado en segmentación/características | — |
| D9 | Reglas declarativas en YAML con `kind` (`reglamentario` / `biomecanico`) y `source` | Vigente | Trazabilidad de cada criterio; distingue faltas reglamentarias de parámetros complementarios | — |
| D10 | Ningún umbral sin fuente verificada y calibración experimental; `null` = `no_configurado` | Vigente | Regla del proyecto: no inventar criterios | Al recibir el reglamento IPF y el marco teórico |
| D11 | Las citas "IPF Reglamento Técnico 2026, sec. ..." de v0.2.0 se tratan como no verificadas | Vigente | El reglamento no está en el proyecto y la referencia [1] del anteproyecto no indica edición (P4) | Al adjuntar el reglamento |
| D12 | Análisis de video grabado como vía principal de validación; el vivo, solo retroalimentación | Vigente (aprobada) | Tiempos reales del video, todos los fotogramas, resultados reproducibles (P2, P11) | — |
| D13 | Retirar los analizadores Dart; ML Kit solo como vista previa | Vigente (aprobada) | Una única fuente de verdad para la evaluación (P15) | — |
| D14 | Corrección de P1 (bloqueo) aplazada a la etapa 8 | Sustituida por D21 (01/12/2026) | La etapa 5 es una refactorización sin cambios de comportamiento; P1 queda documentado con una prueba `xfail` estricta | Etapa 8 |
| D15 | Ángulos 2D en píxeles sobre vista lateral | Provisional | Correcto en el plano sagital; error por perspectiva a medir frente a Kinovea | Etapa 7 |
| D16 | Filtro One Euro en vivo; filtro de fase cero fuera de línea | Provisional | Causal en vivo; el análisis de video puede usar fotogramas futuros | Etapa 7 |
| D17 | No entrenar un modelo de pose; no entrenar un clasificador de errores por ahora | Vigente | Fuera del alcance obligatorio; las reglas son interpretables. Un clasificador requeriría cientos de repeticiones etiquetadas y validación por participante | Si las reglas no alcanzan la concordancia esperada |
| D18 | Sin servicios en la nube ni infraestructura nueva en esta etapa | Vigente | Requisito del usuario; Docker se conserva como opcional | — |
| D19 | Git: `main` = v0.2.0 original; trabajo en ramas `etapa-N/...`; etiqueta `v0.2.0` como punto de restauración | Vigente | No sobrescribir la rama principal; cambios revisables | — |
| D20 | Selección de lado con histéresis (margen 0,1 de confianza media, 5 fotogramas) | Provisional | `best_side` por fotograma alternaba de pierna con confianzas parecidas (E4); los valores son parámetros de estabilización, no criterios técnicos | Etapa 7, con videos propios |
| D21 | Posición inicial y final en ventanas de 1 s antes y después de la repetición | Provisional | Corrige P1/E5: el bloqueo se mide como máximo dentro de la ventana; sin muestras la regla queda `no_evaluable` | Revisar la duración con las grabaciones |
| D22 | Normalizar posiciones con la mediana de las últimas 30 longitudes del segmento | Provisional | Dividir por la longitud del mismo fotograma amplificaba su ruido (E3) | Etapa 7 |
| D23 | Diagnóstico de captura guardado en cada sesión y grabación de landmarks opcional desde el teléfono | Vigente | Permite verificar orientación, rendimiento y calidad sin ver la pantalla, y calibrar con datos reales (E1); la grabación exige consentimiento y `RECORD_LANDMARKS=true` | — |

## Hechos registrados (no son decisiones nuevas)

| Fecha | Hecho | Relación |
| --- | --- | --- |
| 24/11/2026 | Android Gradle Plugin actualizado de 9.1.0 a 9.1.1 para compilar con el entorno de Windows (Flutter 3.50.1, Android SDK 36) | Entorno de D2; no cambia ninguna decisión |
| 24/11/2026 | Entorno de Windows verificado manualmente con comandos individuales: Python 3.11.9, ruff sin observaciones, APK compilado e instalado en el Redmi 13 (Android 16) | Criterio de salida de la etapa 5 (ver DEVELOPMENT_ROADMAP.md) |
| 24/11/2026 | Rediseño visual y ajustes responsivos de la app (commit `50ce5bd`) | Interfaz; falta revisar en el diff que la vista previa ML Kit conserve su aviso de que no evalúa (D13) |
| 26/11/2026 | Pruebas del backend en Windows (Python 3.11.9, `pytest -rA`): 33 aprobadas + 1 `xfailed` (P1) y 1 advertencia no bloqueante de Starlette sobre `httpx` | Criterio de salida de la etapa 5; P1 sigue aplazado (D14) |

## Información pendiente (no se inventa)

- Reglamento técnico oficial IPF (edición vigente).
- Marco teórico actualizado (criterios biomecánicos del Capítulo II).
- URL del repositorio GitHub `powerlifting-ai`.
- Disponibilidad del entrenador y número de participantes para la validación.
