# Protocolo de validación del contador de sentadilla (v1, fijado antes de ver la sesión)

**Estado:** fijado el 2026-12-01 a las 15:14 (hora de Ecuador; commit `878af53`, 20:14:02 UTC).
La sesión de validación (`d8a91d77…`, 5 sentadillas de perfil, total real comunicado antes de
ver resultados) se grabó **antes** (15:12:46–15:13:21); el registro previo es posterior a la grabación
pero anterior al análisis. Lo verificable es que quien evaluó leyó este protocolo antes
de abrir los datos de esa sesión. Una versión anterior de este texto decía 15:15 por error. Este archivo y su commit sirven como registro previo:
ninguna regla de esta página se ajusta con los datos de esa sesión.

Este protocolo es una evaluación **sin conexión** sobre `landmarks.jsonl`. No activa el
contador: `high` y `low` siguen en `null` en `squat/config.yaml`.

## Datos de desarrollo (ya vistos, no sirven para validar)
| Sesión | Contenido real (según el autor) | Uso |
|---|---|---|
| `b002dcd4…` | 5 sentadillas, sin puntos grabados | solo rendimiento |
| `f082de35…` | 5 de frente + 5 de perfil | desarrollo (umbrales 160/140 contaron 10/10) |
| `8f0a36b5…` | 5 en diagonal (prueba fijada, **no superada: 4/5**) | pasa a desarrollo |

## Reglas fijadas
1. **Rodilla evaluada: la más cercana a la cámara.** La grabación no guarda la
   profundidad `z`, así que se aproxima con la pierna mejor detectada: el lado con mayor
   confianza media de cadera, rodilla y tobillo en toda la sesión. El lado queda **fijo
   para toda la sesión**.
2. **Comprobación de vista lateral.** Para cada fotograma con pose:
   `r = ancho de hombros / longitud del torso` (distancia 2D entre hombros dividida entre la
   distancia del punto medio de hombros al punto medio de caderas). Se usa la mediana de
   `r` en los fotogramas en que el ángulo de la rodilla evaluada es < 140°.
   - Vista **lateral válida** si la mediana ≤ 0,35.
   - Justificación (solo datos de desarrollo): grupo lateral de `f082de35` ≈ 0,1–0,25
     (máx. 0,44); diagonal `8f0a36b5` mediana 0,62; frontal ≈ 0,7–1,1.
   - Si la vista no es válida, la sesión se informa como **"vista no válida"** y no se
     usa para validar el contador (tampoco cuenta como acierto).
3. **Contador:** `RepetitionCounter` con `high = 160°`, `low = 140°`, duración mínima
   0,5 s, y también con las ventanas de la configuración; se informan ambos.
4. **Criterio de esta sesión:** acierto si el conteo es exactamente 5. Se informa
   el resultado sea cual sea; no se prueban otros umbrales ni otra rodilla sobre esta sesión.
5. **Alcance:** una sesión de una persona **no valida** los umbrales. Activar el contador
   requiere varias sesiones nuevas, con más personas (con consentimiento), evaluadas con
   estas mismas reglas.

## Detalles de aplicación (fijados por quien evaluó antes de abrir la sesión)
- Rodilla: media de confianza de cadera, rodilla y tobillo en todos los fotogramas,
  con puntos ausentes = 0 e incluyendo interpolados; se comprobó que la media solo con
  puntos presentes eligiera el mismo lado (si no, la evaluación se detenía).
- Vista: fotogramas con `detected = true`, los cuatro puntos del torso y ángulo < 140°;
  mediana sin redondear.
- No se calculó el conteo de la otra rodilla (regla 4).

## Resultados registrados
| Sesión | Uso | Resultado con 160/140 |
|---|---|---|
| `f082de35…` | Desarrollo (datos ya explorados) | 10/10 (total real confirmado por el autor) |
| `8f0a36b5…` | Prueba fijada antes de este protocolo; **no superada**, luego desarrollo | **4/5** (diagonal, según el autor) |
| `d8a91d77…` | Protocolo v1 | **5/5**; vista lateral válida (mediana r = 0,1349); rodilla derecha |

No se combinan en un porcentaje único: solo `d8a91d77…` es una prueba del protocolo v1, y
ya queda usada. Acertar el número no comprueba que cada intervalo coincida con cada
sentadilla (no hay video ni tiempos anotados); el primer intervalo dura ~6 s frente a
~2,3 s del resto. `high` y `low` siguen en `null`.
