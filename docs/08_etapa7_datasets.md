# Etapa 7: datasets públicos y calibración

Investigación del 01/12/2026. Solo se incluyen datos verificados en la página de cada fuente; lo no
verificado se indica como tal.

## Clasificación

| Dataset | Ejercicios | Anotaciones | Vista | Cantidad | Licencia | Clasificación | Uso |
| --- | --- | --- | --- | --- | --- | --- | --- |
| MyDeadlift (Mendeley, DOI 10.17632/w5prmmxyt9.1) | Peso muerto | Técnica por video (correcto, espalda redondeada, rodillas por delante del pie); ángulos MediaPipe por fotograma | Lateral fija, 1080p, 30 fps | 191 videos, 7 sujetos | CC BY 4.0 | ALTAMENTE PERTINENTE | Contador, variables y descriptores del peso muerto, con división por sujeto |
| Penn Action (UPenn, ICCV 2013) | Sentadilla, press de banca (sin peso muerto) | 13 articulaciones 2D por fotograma, visibilidad, cuadro, vista | Varias | 2326 secuencias, 15 acciones | Sin licencia publicada; cita obligatoria | PARCIALMENTE PERTINENTE | Exactitud de la pose (PCK, ángulos 2D) y filtro One Euro |
| RepCount A (TransRAC, CVPR 2022) | Sentadilla, entre otras (banca y peso muerto no confirmados) | Conteo e inicio/fin de cada ciclo | Varias (YouTube) | 1041 videos | Uso académico, sin licencia explícita | PARCIALMENTE PERTINENTE | Contador de sentadilla (MAE, OBO, F1) |
| Fitness-AQA (Parmar et al., ECCV 2022) | No confirmado en Zenodo (el artículo trata errores de sentadilla con barra) | No verificado | No verificado | No verificado | Zenodo indica CC BY 4.0 y, a la vez, "solo uso no comercial" con términos de uso | ÚTIL COMO APOYO | Pendiente: revisar términos en https://github.com/ParitoshParmar/Fitness-AQA antes de descargar |
| Turner et al., arXiv 2608.24384 (Bristol, 2026) | Sentadilla, banca, peso muerto | No publica datos propios | Lateral preferida | 89 videos de fuentes de Kaggle/Roboflow | Artículo CC BY 4.0 | ÚTIL COMO APOYO | Referencia metodológica: BlazePose útil en sentadilla (99,7 %) y peso muerto (99,0 %), menos en banca (73,6 %); conteo por mínimos del ángulo de rodilla |
| Gym Workout/Exercises Video (Kaggle, philosopher0808) | No verificado | Solo clase de video | No verificado | No verificado | No visible | ÚTIL COMO APOYO | No descargado: sin licencia verificable |
| OpenPowerlifting | Resultados de competición | Marcas y atletas, sin video ni cinemática | — | — | — | NO PERTINENTE | No aporta datos de movimiento |

Ningún dataset revisado contiene levantamientos de competición IPF con decisiones de jueces; los
umbrales reglamentarios siguen pendientes de grabaciones propias con el criterio de referencia.
Tampoco se encontró un dataset de press de banca con repeticiones anotadas.

## Organización

```
datasets/external/manifest.json        fuentes, licencias y uso (versionado)
datasets/external/<nombre>/README.md   ficha del dataset (versionado)
datasets/external/<nombre>/DOWNLOAD.json  URL, fecha, tamaño y SHA-256 (versionado)
datasets/external/<nombre>/original/   datos originales sin modificar (NO versionado)
datasets/processed/<nombre>/landmarks/ caché de puntos crudos de MediaPipe (NO versionado)
datasets/annotations/                  anotaciones propias (vacío)
datasets/reports/                      métricas agregadas en JSON y resumen Markdown
```

## Orden de ejecución (en la laptop, con el entorno del backend)

```
pip install -r backend/requirements-calibration.txt
python scripts/calibration/download_datasets.py penn_action mydeadlift repcount_a
python scripts/calibration/extract_landmarks.py penn_action
python scripts/calibration/extract_landmarks.py repcount_a
python scripts/calibration/extract_landmarks.py mydeadlift
python scripts/calibration/evaluate_pose.py
python scripts/calibration/calibrate_filters.py
python scripts/calibration/calibrate_repetitions.py squat
python scripts/calibration/calibrate_repetitions.py deadlift
python scripts/calibration/evaluate_biomechanics.py
python scripts/calibration/generate_calibration_report.py
```

Ningún script modifica `config.yaml` ni `SignalConfig`. Los valores elegidos se copian a mano, con el
valor anterior y el informe que los justifica, y se marcan como experimentales.

## Criterios fijados antes de ver los resultados

- **Pose:** no se cambia de modelo; solo se mide.
- **Filtro:** se cambia solo si la mejora en las secuencias de prueba es positiva y su IC 95 % bootstrap
  no incluye el cero.
- **Contador:** menor MAE de conteo en calibración, luego mayor F1, luego mayor histéresis; el conjunto de
  prueba se evalúa una sola vez. MyDeadlift se divide por sujeto (sin fuga); RepCount por video (no
  identifica sujetos).
- **Reglas:** los descriptores de MyDeadlift son experimentales (biomecánicos), no reglamentarios.
