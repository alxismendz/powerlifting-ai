# Peso muerto: espalda redondeada y rodillas adelantadas; "sin descenso" y FPS (2026-12-05)

Pedido del autor: añadir al peso muerto las reglas de espalda redondeada y rodillas
adelantadas, calibradas con MyDeadlift; corregir "sin descenso" para que no dependa de los
FPS; cambiar el botón a "Iniciar análisis". Scripts: `scripts/calibration/calibrate_deadlift_faults.py`
(calibración) y `scripts/calibration/evaluate_three_lifts.py` (evaluación).

## 1. Errores del peso muerto (MyDeadlift)

Política fijada antes de ver los resultados: entrenamiento con los sujetos 01, 02, 03, 05 y
06; prueba con 04 y 07 (división de los autores), una sola vez. Umbral = máxima exactitud
equilibrada entre "correcto" y el error en entrenamiento (en empate, el más permisivo).

Medidas nuevas (por fotograma, lado elegido por el sistema; máximo o mínimo durante el tirón):

* `knee_forward`: distancia horizontal rodilla − punta del pie, en el sentido en que mira la
  persona, en longitudes de pierna (> 0 = rodilla por delante). Característica `max_knee_forward`.
* Espalda redondeada (sin puntos de la columna, aproximación 2D): `back_angle` = ángulo
  cadera–hombro–oreja (180° = alineados) y `back_deviation` = desviación del hombro hacia la
  espalda respecto a la recta cadera–oreja. Se eligió con entrenamiento la de mayor exactitud
  equilibrada: **`min_back_angle`**.

| Regla | Umbral | Entrenamiento (sens. / espec. / exactitud eq.) | **Prueba 04 y 07** | Decisión |
|---|---|---|---|---|
| Espalda redondeada (`min_back_angle ≥`) | 144,7° | 0,50 / 0,74 / 0,62 | **0,28 / 1,00 / 0,64** | **Activa, sin validar** |
| Rodillas adelantadas (`max_knee_forward ≤`) | −0,10 | 0,53 / 0,59 / 0,56 | **0,55 / 0,47 / 0,51** | **Solo referencia** (azar) |

* **Espalda redondeada:** en la prueba no marca ningún levantamiento correcto, pero solo
  detecta 5 de 18 espaldas redondeadas. Se activa como `borrador` ("Umbral sin validar").
* **Rodillas adelantadas:** en la prueba acierta como el azar (0,51). Activarla daría
  "Corregir" aleatorios, así que queda registrada con su valor de referencia y **sin decidir**
  (`threshold: null`). Posibles causas: vista de las cámaras de MyDeadlift, oclusión del pie,
  error de la punta del pie en 2D.
* Ambas son criterios **biomecánicos**, no reglamentarios.

## 2. "Sin descenso" y los FPS

Se comprobó con los mismos clips a ~30 FPS y reducidos a ~7,5 FPS (1 de cada 4 fotogramas):

| Datos | p50 / p95 a 30 FPS | p50 / p95 a 7,5 FPS |
|---|---|---|
| Penn Action, sentadilla | 0,176 / 5,04 | 0,065 / 1,89 |
| MyDeadlift | 0,000 / 0,038 | 0,000 / 0,016 |

Se probaron, sin éxito, el remuestreo a 10 Hz, el suavizado en ventana temporal (0,2–0,5 s) y
exigir que la bajada dure 0,2–0,4 s: la medida siguió cambiando con los FPS (el filtro de pose
y la segmentación también dependen de la frecuencia). **No se pudo hacer independiente de los
FPS de forma demostrable.** Solución aplicada:

* **Umbral calibrado a la frecuencia de la app**: sentadilla 0,195 (repeticiones propias del
  Redmi 13, 4,5–9 FPS; sin cambio); peso muerto **0,042 → 0,016** (p95 de MyDeadlift a ~7,5 FPS).
* **Fuera de 3–12 FPS la regla devuelve "no evaluable"** (en vez de un "no cumple" poco fiable).
  Con datasets a 30 FPS ya no da falsos "no cumple" (Penn: de 103/208 a "no evaluable").
* Referencia: con 86 repeticiones propias el p95 de la sentadilla sería 0,122 (antes 0,195 con 30);
  no se cambió el umbral activo.

## 3. Resultado de la evaluación completa (sin cambios en el conteo)

| Datos | Conteo exacto (antes = ahora) | Retroalimentación nueva |
|---|---|---|
| Redmi 13, sentadilla propia (18) | 17/18 | "sin descenso": 1 no cumple, 2 no evaluables |
| Penn sentadilla (sin espera) | 80,3 % | "sin descenso": 205/208 no evaluables (30 FPS) |
| MyDeadlift (instalada) | 95,3 % | espalda redondeada: correctos 16/80, rodillas adelantadas 9/54, **espalda redondeada 20/48** (todos los sujetos) |

## 4. App
El botón principal dice **"Iniciar análisis"**. El catálogo de la app incluye las medidas
nuevas (alineación de la espalda y rodilla respecto a la punta del pie).
