# Pruebas sin conexión de los tres ejercicios (2026-12-05)

Código y configuración del servidor instalado: **`1b09b65`** (PR #7). No se cambió ningún
umbral. Script: `scripts/calibration/evaluate_three_lifts.py <repo> <salida.json>` (solo
lectura; usa las mismas clases que el servidor sobre las cachés de puntos).

Fijado antes de ver los resultados: dos variantes (**instalada** y **sin espera**, es decir
`arm_s = 0` y `start_in_rest = false`) y, para Penn Action, una referencia de conteo calculada
con los **puntos anotados a mano** (valles del ángulo de rodilla o codo con prominencia ≥ 40°).
Esa referencia es una aproximación, no un total anotado.

## Conteo

| Datos | Total real | Variante | Exactos | MAE | Contadas / reales | Clips en 0 |
|---|---|---|---|---|---|---|
| Redmi 13, sentadilla lateral propia (18 sesiones) | 5 por sesión (autor) | instalada | **17/18** | 0,11 | 88 / 90 | 0 |
| RepCount A, sentadilla (135 clips) | anotado | instalada | 20,7 % | 5,87 | 822 / 1556 | 68 |
| | | sin espera | 43,7 % | 2,58 | 1334 / 1556 | 16 |
| RepCount A, solo prueba (18) | anotado | sin espera | 27,8 % | 3,11 | 122 / 164 | 3 |
| Penn Action, sentadilla (218) | referencia de puntos | instalada | 6 % | 0,95 | **0** / 208 | 218 |
| | | sin espera | **80,3 %** | 0,20 | 208 / 208 | 22 |
| Penn Action, press de banca (109) | referencia de puntos | instalada | 11 % | 0,89 | **0** / 97 | 109 |
| | | sin espera | 52,3 % | 0,51 | 72 / 97 | 46 |
| MyDeadlift, peso muerto (191) | 1 por video | instalada | **95,3 %** | 0,05 | 182 / 191 | 9 |
| | | sin espera | 98,4 % | 0,02 | 188 / 191 | 3 |
| MyDeadlift, sujetos de prueba 04 y 07 (60) | 1 por video | instalada | 95 % | 0,05 | 57 / 60 | 3 |

Lectura:

* **Espera inicial (`arm_s = 2 s`):** los clips públicos empiezan ya en movimiento y duran
  pocos segundos, así que el contador nunca se arma (Penn queda en 0). **No es un fallo del uso
  en vivo**, donde la persona espera quieta (sentadilla: prueba prospectiva 5/5). Para evaluar
  los umbrales con estos datos se usa la variante sin espera.
* **Sentadilla:** muy bien en las grabaciones propias de perfil (17/18; falla `4c34342f`,
  repeticiones poco profundas) y en Penn (80 % frente a la referencia). Mal en RepCount A
  (vídeos de fitness desde cualquier ángulo, muchas repeticiones seguidas): el contador está
  pensado para vista lateral.
* **Press de banca:** 52 % exacto frente a la referencia; en 46 de 109 clips no cuenta nada
  (sobre todo en vista frontal: 19 de 37). Mejor de perfil derecho (68 %). **Sin pruebas con
  el Redmi 13.**
* **Peso muerto:** 95 % con una repetición por video. `start_in_rest` pierde 6 repeticiones
  más que sin él (clips que no empiezan en la barra). **Sin pruebas con el Redmi 13.**

## Retroalimentación (veredictos sin validar)

| Datos | Repeticiones | Con algún "no cumple" | Mensaje más frecuente |
|---|---|---|---|
| Redmi 13, sentadilla propia | 88 | 26 (30 %) | bloqueo final (11) / inicial (10) |
| Penn sentadilla (sin espera) | 208 | 121 (58 %) | "descenso durante la subida" (103) |
| Penn press de banca (sin espera) | 72 | 54 (75 %) | "Mantén la barra inmóvil en el pecho" (52) |
| MyDeadlift **correcto** | 80 | 18 (22,5 %) | sin descenso (7) |
| MyDeadlift **rodillas adelantadas** | 54 | 8 (15 %) | bloqueo de rodilla (6) |
| MyDeadlift **espalda redondeada** | 48 | 2 (4 %) | hombros (2) |

Lectura:

* **El sistema siempre produce retroalimentación** en los tres ejercicios (13 reglas con
  umbral sin validar; la profundidad de sentadilla solo como referencia).
* **Peso muerto: las reglas no detectan los errores del dataset.** Los levantamientos
  incorrectos reciben **menos** "no cumple" que los correctos. Es esperable: ninguna regla
  mide la espalda redondeada ni las rodillas delante de la punta del pie. Las reglas actuales
  (bloqueo, hombros, sin descenso) evalúan otros criterios.
* **"Sin descenso durante la subida"** marca la mitad de las sentadillas de Penn: el umbral
  0,195 se calculó con el Redmi a ~7 FPS y Penn va a ~30 FPS (más ruido entre fotogramas).
  Depende de la frecuencia de captura.
* **Pausa del press de banca:** las repeticiones de Penn no tienen pausa (rebote), así que
  marcarlas puede ser correcto según el criterio de pausa; pero el umbral y la velocidad de
  muñeca no están validados (`docs/11`, `docs/14`).

## Qué falta para considerarlo completo

1. **Probar press de banca y peso muerto con el Redmi 13** (criterio propuesto: 5 sesiones de
   5, ≥ 4 exactas y error ≤ 2, como la sentadilla).
2. **Peso muerto:** si la tesis debe detectar espalda redondeada o rodillas adelantadas, hace
   falta añadir medidas y reglas nuevas, calibradas con MyDeadlift y comprobadas con
   sujetos de prueba distintos.
3. **"Sin descenso":** normalizar por la frecuencia de captura o calibrar con datos a la misma
   frecuencia que el teléfono.
4. **Press de banca:** definir la vista (los datos favorecen el perfil) y comprobar el
   contador con totales reales.
