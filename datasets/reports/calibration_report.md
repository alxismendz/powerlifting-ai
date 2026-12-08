# Informe de calibración (2026-12-01)

Generado por `scripts/calibration/generate_calibration_report.py` a partir de los JSON de esta carpeta.
Los valores son experimentales: dependen de datasets públicos que no son de competición IPF.

## Datasets descargados

| Dataset | Fecha | Archivos | Licencia |
| --- | --- | --- | --- |
| mydeadlift | 2026-12-01 | 192 | CC BY 4.0 |
| penn_action | 2026-12-01 | 1 | No indicada en la página oficial; solo se pide citar el artículo. Uso académico, sin redistribución. |
| repcount_a | 2026-12-01 | 4 | Uso académico según los autores; sin licencia explícita. Descarga manual desde la fuente oficial (la réplica de Hugging Face respondió 401 el 01/12/2026 y no se usa). |

## Modelo de pose frente a Penn Action

| Grupo | Sec. | Detección | PCK@0,2 | PCK@0,2 filtrado | Rodilla MAE ° | Cadera MAE ° | Codo MAE ° | ms |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| bench_press | 140 | 0.833 | 0.606 | 0.564 | 19.2 | 23.9 | 32.2 | 14.7 |
| bench_press/front | 46 | 0.815 | 0.533 | 0.517 | 21.9 | 34.2 | 33.8 | 14.7 |
| bench_press/left | 47 | 0.771 | 0.535 | 0.486 | 21.5 | 19.6 | 34.1 | 14.6 |
| bench_press/right | 47 | 0.901 | 0.730 | 0.670 | 16.3 | 20.1 | 28.6 | 14.6 |
| squat | 231 | 0.961 | 0.903 | 0.845 | 15.4 | 16.8 | 17.5 | 14.0 |
| squat/back | 10 | 1.000 | 0.993 | 0.931 | 11.9 | 16.9 | 14.7 | 13.8 |
| squat/front | 41 | 0.991 | 0.983 | 0.979 | 15.9 | 22.1 | 12.5 | 13.7 |
| squat/left | 101 | 0.931 | 0.846 | 0.772 | 16.2 | 14.7 | 23.1 | 14.1 |
| squat/right | 79 | 0.976 | 0.897 | 0.818 | 14.6 | 14.2 | 19.0 | 13.9 |
| total | 371 | 0.916 | 0.796 | 0.744 | 16.2 | 18.6 | 22.6 | 14.2 |

- PCK: un punto no detectado cuenta como incorrecto.
- 'flip': se intercambia izquierda/derecha por fotograma cuando reduce el error; Penn Action no documenta si 'left' es el lado de la persona o el de la imagen. Como el intercambio se elige con la referencia, el PCK 'flip' es una cota optimista; el PCK sin 'flip' es la cota pesimista.
- Los ángulos de referencia salen de puntos anotados a mano en 2D: miden la concordancia con el anotador, no el ángulo anatómico 3D.
- Los fotogramas con cuadro de persona de tamaño 0 se excluyen (excluded_zero_bbox_frames).
- La cabeza de Penn Action no se evalúa (no hay equivalente exacto en el esqueleto canónico).

## Filtro One Euro

Actual: min_cutoff=1.0, beta=0.05. Fotogramas excluidos por cuadro de tamaño 0: 15.

**total** (entrenamiento 183, prueba 188): elegido min_cutoff=5.0, beta=0.5.

| Prueba | Error | Temblor | Retraso (fot.) | PCK@0,1 |
| --- | --- | --- | --- | --- |
| actual | 0.1288 | 0.0204 | 0.0 | 0.678 |
| elegido | 0.1280 | 0.0276 | 0.0 | 0.680 |
| sin_filtro | 0.1279 | 0.0314 | 0.0 | 0.681 |

Mejora del error: 0.00074 (0.6%), IC 95 % [0.00053, 0.00096]. ¿Cambiar? no (no cumple: relative_error_reduction_ge_1pct, jitter_not_worse, not_on_grid_edge).

**bench_press** (entrenamiento 69, prueba 71): elegido min_cutoff=5.0, beta=0.01.

| Prueba | Error | Temblor | Retraso (fot.) | PCK@0,1 |
| --- | --- | --- | --- | --- |
| actual | 0.1723 | 0.0278 | -1.0 | 0.526 |
| elegido | 0.1723 | 0.0277 | -1.5 | 0.526 |
| sin_filtro | 0.1718 | 0.0406 | -2.0 | 0.526 |

Mejora del error: -0.0 (-0.0%), IC 95 % [-0.00092, 0.00055]. ¿Cambiar? no (no cumple: ci95_excludes_zero, relative_error_reduction_ge_1pct, not_on_grid_edge).

**squat** (entrenamiento 114, prueba 117): elegido min_cutoff=5.0, beta=0.5.

| Prueba | Error | Temblor | Retraso (fot.) | PCK@0,1 |
| --- | --- | --- | --- | --- |
| actual | 0.1035 | 0.0160 | 0.5 | 0.766 |
| elegido | 0.1026 | 0.0226 | 0.0 | 0.768 |
| sin_filtro | 0.1024 | 0.0261 | 0.0 | 0.769 |

Mejora del error: 0.00095 (0.9%), IC 95 % [0.00073, 0.00118]. ¿Cambiar? no (no cumple: relative_error_reduction_ge_1pct, jitter_not_worse, not_on_grid_edge).

- Error = distancia media / max(ancho, alto) del cuadro de la persona, solo puntos visibles; se excluyen los fotogramas con cuadro de tamaño 0.
- Se recomienda cambiar solo si se cumplen las cuatro comprobaciones de 'checks'. Las de mejora relativa ≥ 1 %, temblor no peor y no estar en el borde de la rejilla se añadieron el 01/12/2026 después de la primera ejecución, al ver mejoras de 0,0008 con más temblor.
- Penn Action no publica la frecuencia de muestreo; se asumió 30 fps (afecta a beta y min_cutoff).
- La división train/test de Penn Action es por video; el dataset no identifica sujetos.

## Contador: squat (repcount_a)

Señal `knee_angle`; videos: calibración 117, prueba 18. Elegido high=160.0, low=140.0 (antes {'high': None, 'low': None}).

| Conjunto | MAE | MAE normalizado | OBO | Exacto | Precisión | Exhaustividad | F1 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| calibration | 2.128 | 0.242 | 0.650 | 0.513 | 0.681 | 0.618 | 0.648 |
| test | 3.167 | 0.441 | 0.500 | 0.278 | 0.622 | 0.482 | 0.543 |
| test sin origen compartido | 2.538 | 0.480 | 0.538 | 0.308 | 0.321 | 0.230 | 0.268 |
| referencia: siempre 10 | 7.556 | 2.302 | 0.000 | 0.000 | — | — | — |

## Contador: deadlift (mydeadlift)

Señal `hip_angle`; videos: calibración 131, prueba 60. Elegido high=155.0, low=75.0 (antes {'high': None, 'low': None}).

| Conjunto | MAE | MAE normalizado | OBO | Exacto | Precisión | Exhaustividad | F1 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| calibration | 0.015 | 0.015 | 1.000 | 0.985 | — | — | — |
| test | 0.017 | 0.017 | 1.000 | 0.983 | — | — | — |

## Contador: bench_press

Sin dataset público con repeticiones anotadas: no calibrado.

## Variables del peso muerto (MyDeadlift)

| Variable | Fotogramas | MAE ° | Sesgo ° | r |
| --- | --- | --- | --- | --- |
| knee_angle | 21446 | 8.05 | 3.3 | 0.9408 |
| hip_angle | 21446 | 6.47 | -1.54 | 0.9688 |
| trunk_inclination | 21446 | 5.03 | 2.64 | 0.9447 |

Desfase de fotogramas elegido: 0 ({'-1': 7.01, '0': 6.52, '1': 6.62, '2': 7.17}).

| Error:descriptor | AUC calibración | AUC prueba | Sens. prueba | Espec. prueba |
| --- | --- | --- | --- | --- |
| rounded_back:min_hip_angle | 0.402 | 0.200 | 0.550 | 0.800 |
| rounded_back:min_knee_angle | 0.811 | 0.978 | 0.950 | 0.900 |
| rounded_back:max_trunk_inclination | 0.809 | 0.998 | 0.950 | 1.000 |
| rounded_back:max_knee_ahead_of_toe | 0.261 | 0.142 | 0.750 | 0.850 |
| knees_beyond_toes:min_hip_angle | 0.352 | 0.480 | 0.500 | 0.800 |
| knees_beyond_toes:min_knee_angle | 0.110 | 0.000 | 1.000 | 0.850 |
| knees_beyond_toes:max_trunk_inclination | 0.028 | 0.380 | 1.000 | 0.550 |
| knees_beyond_toes:max_knee_ahead_of_toe | 0.792 | 0.600 | 1.000 | 0.600 |

- La consistencia compara dos implementaciones sobre MediaPipe, no frente a una referencia de captura de movimiento.
- El CSV numera los fotogramas desde 1 (en 8 videos desde 2): se prueban desfases -1..2 y se informa el de menor error (frame_offset).
- La espalda redondeada es curvatura de la columna: los puntos 2D de hombro y cadera no la observan directamente. Una AUC alta puede deberse a variables asociadas (más inclinación del tronco, otra posición de la cámara o del sujeto), no a medir la curvatura.
- AUC < 0,5 indica relación en sentido contrario. Con 2 sujetos de prueba y 8 combinaciones evaluadas, ningún resultado basta para crear una regla.

