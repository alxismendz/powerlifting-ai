# RepCount (parte A)

| Campo | Valor |
| --- | --- |
| Fuente | ShanghaiTech SVIP Lab. Hu et al., TransRAC, CVPR 2022 |
| Página oficial | https://svip-lab.github.io/dataset/RepCount_dataset.html |
| Descarga oficial | OneDrive (código `repcount`) o Baidu (código `svip`), enlaces en la página; no automatizable |
| Réplica de Hugging Face | `momo321654/RepCountA-videos` respondió HTTP 401 el 01/12/2026: no se usa |
| Cómo obtenerlo | Descarga manual oficial y extracción en `original/`; `download_datasets.py repcount_a` solo comprueba y registra la copia |
| Licencia | "Uso académico" según los autores; sin licencia explícita. **No se redistribuye** |
| Contenido | Parte A: 1041 videos de YouTube con divisiones train/valid/test |
| Anotaciones | Conteo de repeticiones y fotogramas de inicio y fin de cada ciclo |
| Clase usada | `squat` (sentadilla). No se confirmó press de banca ni peso muerto |

## Uso en el sistema

`calibrate_repetitions.py squat`: elige `high`/`low` del contador con train + valid y lo evalúa en test
(MAE de conteo, OBO, precisión/exhaustividad/F1 de intervalos con IoU ≥ 0,5).

## Limitaciones

- Videos de fitness grabados desde cualquier ángulo, muchos frontales: el ángulo de rodilla 2D es menos
  fiable que en la vista lateral recomendada por el sistema.
- No identifica sujetos: la división oficial es por video y podría repetir personas entre conjuntos.
- No es sentadilla de competición (sin barra o con cargas ligeras en muchos casos).
