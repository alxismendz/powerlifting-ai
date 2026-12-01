# Penn Action

| Campo | Valor |
| --- | --- |
| Fuente | University of Pennsylvania. Zhang, Zhu y Derpanis, ICCV 2013 |
| Página | https://dreamdragon.github.io/PennAction |
| Descarga | https://www.cis.upenn.edu/~kostas/Penn_Action.tar.gz |
| Licencia | No indicada en la página oficial; solo se pide citar el artículo. Se usa con fines académicos y **no se redistribuye** |
| Contenido | 2326 secuencias de 15 acciones, fotogramas RGB de hasta 640×480 |
| Anotaciones | Por fotograma: 13 articulaciones (x, y, visibilidad), cuadro de la persona, vista aproximada, clase, indicador train/test |
| Clases usadas | `squat` (sentadilla, 231 secuencias; la página la llama "squats") y `bench_press` (press de banca, 140). No incluye peso muerto |
| Fecha de descarga | Ver `DOWNLOAD.json` (lo escribe `download_datasets.py`) |

## Uso en el sistema

- `evaluate_pose.py`: PCK@0,1/0,2 y error angular 2D de rodilla, cadera y codo frente a los puntos anotados.
- `calibrate_filters.py`: elige `min_cutoff` y `beta` del filtro One Euro con las secuencias `train` y lo evalúa en `test`.

## Transformaciones

Ninguna sobre los originales (`original/`). `extract_landmarks.py` lee los JPG sin redimensionarlos
(para que las coordenadas coincidan con las anotaciones) y escribe la caché en
`datasets/processed/penn_action/landmarks/<secuencia>/`.

## Limitaciones

- Videos de YouTube de fitness, no de competición IPF; pocas tomas laterales estrictas.
- No publica la frecuencia de muestreo; se asume 30 fps.
- No documenta si `left` es el lado de la persona o el de la imagen: se informa el PCK con y sin intercambio.
- Las anotaciones son 2D manuales: miden concordancia con el anotador, no el ángulo anatómico 3D.
- Sin repeticiones anotadas: no sirve para calibrar el contador.
