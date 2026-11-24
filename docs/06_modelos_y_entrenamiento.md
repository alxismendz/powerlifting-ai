# Modelos de IA y entrenamiento

Hay que distinguir tres cosas:

| Componente | Qué hace | ¿Se entrena? | Estado |
|---|---|---|---|
| **1. Modelo de pose preentrenado** | Imagen → puntos clave | No (se usa tal cual) | Listo: MediaPipe (por defecto) o YOLO-pose |
| **2. Algoritmos deterministas** | Puntos → ángulos, fases, repeticiones, reglas IPF | No; se **calibran** umbrales | Implementado; umbrales en `null` hasta validar |
| **3. Modelo de técnica (opcional)** | Serie de puntos de una repetición → clase técnica | Sí, con datos propios | Preparado (grabación y etiquetas); no implementado |

**Recomendación:** no entrenar un modelo de pose desde cero. Con 4 GB de VRAM y pocos datos, un modelo propio sería peor que los preentrenados, entrenados con cientos de miles de imágenes. Lo razonable para la tesis es el componente 2, y el 3 solo si las reglas no alcanzan la concordancia esperada.

## Motores de pose disponibles

| Motor | Puntos | Hardware | Ventaja | Limitación |
|---|---|---|---|---|
| MediaPipe `lite` / `full` / `heavy` | 33 | CPU | Sin GPU, Apache-2.0, seguimiento temporal | Sin GPU en Windows; una persona |
| YOLO11n-pose (opcional) | 17 (COCO) | GPU GTX 1650 (CUDA) o CPU | Usa la GPU; *fine-tuning* sencillo | AGPL-3.0; no incluye talón ni punta del pie |
| `fake` | 21 | — | Pruebas sin modelo | No analiza la imagen |

Para cambiar de motor: `POSE_BACKEND=yolo` en `.env`, después de instalar PyTorch con CUDA y `pip install -r backend/requirements-gpu.txt` y ejecutar `python scripts/download_models.py --yolo`. La GTX 1650 (4 GB) es suficiente para inferir con YOLO11n/s-pose en media precisión (FP16) y para *fine-tuning* de modelos pequeños con lotes reducidos.

Para añadir otro motor (p. ej., RTMPose con ONNX Runtime): crear una clase que implemente `PoseEstimator.estimate()`, traducir sus índices al esqueleto canónico (`pose/skeleton.py`) y registrarla en `pose/factory.py`.

## Flujo para construir un dataset propio

1. Consentimiento informado de cada participante.
2. `.env`: `RECORD_LANDMARKS=true` (y `RECORD_FRAMES=true` si se necesitan imágenes) y enviar `"record": true` en el mensaje `start` (opción a añadir en la app cuando se requiera).
3. Cada sesión queda en `datasets/raw/<id>/landmarks.jsonl` y cada repetición en la base de datos con sus características.
4. El entrenador etiqueta cada repetición: `PUT /api/v1/repetitions/{id}/reference` con `{"label": {"squat_depth": "no_cumple"}}`.
5. Con las etiquetas se **calibran los umbrales** (curvas ROC, máximo kappa) y se mide la concordancia (Cap. II, 2.4.2).
6. Solo si hace falta: entrenar un clasificador ligero (p. ej., *gradient boosting* sobre características por repetición, o una red 1D sobre la serie temporal de ángulos), versionarlo en `models/registry.yaml` (sección `technique`) y cargarlo desde un nuevo módulo en `exercises/`.
