# MyDeadlift Dataset

| Campo | Valor |
| --- | --- |
| Título | MyDeadlift Dataset: Labeled Deadlift Videos and Biomechanical Angle Data |
| Fuente | Duta Wacana Christian University (Yogyakarta). Mendeley Data, versión 1, 21/07/2026 |
| DOI | 10.17632/w5prmmxyt9.1 |
| Página | https://data.mendeley.com/datasets/w5prmmxyt9/1 |
| Licencia | CC BY 4.0 (permite redistribuir citando). Aun así los videos **no se suben** al repositorio por tamaño y porque muestran a personas |
| Contenido | 191 videos de una repetición cada uno, 7 participantes varones, vista lateral fija, iPhone 13, 1920×1080, 30 fps |
| Etiquetas | Por video: correcto (GB, 83), espalda redondeada (PB, 54), rodillas por delante de la punta del pie (LLK, 54) |
| División por sujeto (autores) | Entrenamiento: sujetos 01, 02, 03, 05, 06 (131 videos). Prueba: sujetos 04 y 07 (60 videos) |
| Datos derivados | CSV con 21 813 registros por fotograma: ángulos de rodilla, cadera y espalda respecto de la vertical (MediaPipe) |

## Uso en el sistema

- `calibrate_repetitions.py deadlift`: contador de peso muerto (referencia: 1 repetición por video), división por sujeto.
- `evaluate_biomechanics.py`: consistencia de los ángulos con los publicados y AUC de descriptores frente a las etiquetas.

## Limitaciones

- Peso muerto de gimnasio, no de competición IPF; las etiquetas son de técnica, no de jueces.
- Los ángulos publicados también salen de MediaPipe: la comparación mide consistencia, no exactitud.
- Las etiquetas de sujeto se leen del nombre del archivo; los videos sin sujeto o etiqueta reconocibles se
  informan y no se procesan.
