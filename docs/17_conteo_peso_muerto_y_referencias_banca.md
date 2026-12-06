# 17. Conteo del peso muerto en el bloqueo y medidas de referencia del press de banca

Fecha: 2026-12-06. Pedido del autor: "Revisa mi última sesión de peso muerto (5 reales, contó 4)
y corrige el inicio del contador. En press de banca agrega medidas de pies en el suelo y quietos,
y de cadera sobre el banco, como referencia sin veredicto."

## 1. Peso muerto: diagnóstico

Se reprodujeron sin conexión las 6 sesiones de peso muerto del 2026-12-06 (base de prueba
`pruebas_etapa6.db`, grabaciones de puntos clave; 5 repeticiones reales en cada una). Todas
contaron 4 en vivo.

* **El inicio era correcto.** Con `start_in_rest` el contador se arma al ver la cadera
  flexionada en la barra (≤ 75°), entre 9 y 13,5 s, y excluye el acercamiento de pie. Sin
  `start_in_rest` también salían 5, pero contando el acercamiento como repetición y perdiendo
  igualmente la última: era un acierto por error.
* **El fallo estaba en el final.** Una repetición se cerraba al volver a la barra (cadera ≤ 75°).
  La serie terminaba de pie con la barra (cadera ~175–180° hasta el final de la grabación), así
  que la 5.ª repetición llegaba al bloqueo y nunca se cerraba; `flush` solo entregaba
  repeticiones ya cerradas.

## 2. Corrección: conteo en el bloqueo (`count_on_turn`)

Nueva opción del contador, activa solo en el peso muerto (`counter.count_on_turn: true`):

* la repetición se **cuenta al llegar al bloqueo** (cadera ≥ 155°), o en cuanto cumple la
  duración mínima (0,5 s) si el tirón fue más rápido;
* se sigue **entregando y evaluando al volver a la barra**, con las mismas muestras que antes
  (las repeticiones intermedias no cambian);
* si la sesión termina de pie, `flush` entrega la repetición con las muestras hasta el final.

No cambia ningún umbral ni regla. Sentadilla y press no usan la opción.

| Datos | Antes | Ahora |
|---|---|---|
| 6 sesiones propias de peso muerto (5 reales c/u) | 4, 4, 4, 4, 4, 4 | **5, 5, 5, 5, 5, 5** |
| MyDeadlift, configuración instalada | 95,3 % exacto | 95,3 % (sin cambio) |
| MyDeadlift, sin espera | 98,4 % | 99,0 % |
| Sentadilla propia Redmi (18: 17 exactas), Penn, RepCount | — | idénticos |

## 3. Press de banca: pies y cadera (referencia, sin veredicto)

Medidas nuevas por repetición, respecto a la posición de partida (reposo con los brazos
extendidos antes de la repetición; si no hay, las primeras muestras):

| Característica | Qué mide | Unidad |
|---|---|---|
| `max_foot_rise` | subida del talón (o tobillo): pies apoyados | longitudes de pierna (rodilla–tobillo) |
| `max_foot_shift` | desplazamiento 2D del pie: pies quietos | longitudes de pierna |
| `max_hip_rise` | subida de la cadera: cadera sobre el banco | longitudes de tronco (hombro–cadera) |

Reglas `bench_feet_flat`, `bench_feet_still` y `bench_hip_on_bench` con **umbral `null`**: la
app muestra la medida y "Umbral pendiente de calibración: se muestra la medida, sin juicio". Tipo
reglamentario con fuente IPF **no verificada** (edición por definir).

Sin referencia muestral: en Penn Action (85 repeticiones) los pies suelen quedar fuera de cuadro
o tapados; p50/p95 = 0,09/2,06 (subida del pie), 0,44/4,11 (desplazamiento) y 0,06/0,52
(cadera): el p95 es ruido, no un límite. En la única sesión propia del Redmi (5 repeticiones) los
valores fueron ≤ 0,08 (subida del pie), ≤ 0,27 (desplazamiento) y ≤ 0,03 (cadera). Hacen falta
grabaciones propias, incluidas repeticiones con el error, para fijar umbrales.

Limitaciones: aproximaciones 2D; no detectan el contacto real con el suelo o el banco, y la
cámara debe ver la pierna y la cadera (vista lateral).

## 4. Prueba en vivo (2026-12-06, 05:52–05:58) y recorte de la última repetición

7 sesiones nuevas de peso muerto con 5 repeticiones reales: **las 7 contaron 5 (35/35)**.

La última repetición de cada serie (cerrada al terminar de pie) incluía todo el tiempo de pie
(4,4–5,3 s): el punto crítico y el tirón se calculaban sobre cambios de postura posteriores al
bloqueo. Corrección: al cerrarla en `flush` se recorta a `post_window_s` (1 s) después del primer
bloqueo (duración 1,3–1,7 s, como las demás). Repeticiones 1–4: sin cambios. "No cumple" en la
5.ª (7 repeticiones): espalda redondeada 5 → 4, sin descenso 6 → 5, hombros 4 → 4. MyDeadlift,
Penn, RepCount y sentadilla propia: idénticos.

Observación (sin cambio de umbrales): en las 35 repeticiones "sin descenso" (≤ 0,016) no se
cumple en el 71 %, hombros en el 46 % y espalda redondeada en el 43 %. Sin saber qué
repeticiones tenían errores reales no se puede decir si son aciertos o falsas alarmas.

## 5. Recalibración con las 35 repeticiones propias (decisión del autor, 2026-12-06)

El autor indicó que las 35 repeticiones fueron correctas (solo en algunas no llevó los hombros
atrás). Se recalibraron dos reglas con el mismo método de docs/11 (p95 / p5 de repeticiones
correctas); hombros sin cambios (0,0).

| Regla | Antes | Ahora | "No cumple" en las 35 | MyDeadlift (instalada) |
|---|---|---|---|---|
| Sin descenso (≤) | 0,016 (MyDeadlift a 7,5 FPS) | **0,062** (p95 propio, ~10 FPS) | 25 → 2 | no evaluable a 30 FPS (sin cambio) |
| Espalda redondeada (≥) | 144,7 (MyDeadlift) | **132,9** (p5 propio) | 15 → 3 | redondeadas detectadas 20/48 → 4/48; correctas marcadas 16/80 → 7/80 |
| Hombros detrás de la barra (≤) | 0,0 | 0,0 | 16 (sin cambio) | sin cambio |

Limitaciones: un solo sujeto, una cámara y un día; los umbrales siguen en estado borrador. La
espalda redondeada pierde casi toda su capacidad de detección en MyDeadlift: con este ángulo 2D
(cadera–hombro–oreja) la espalda correcta del autor y las redondeadas del dataset se solapan.

## 6. Sentadilla: tolerancia al rebote leve (decisión del autor, 2026-12-06)

En la prueba con cuenta (2 series de 5 sentadillas, 06:35) el autor consideró correctas todas las
repeticiones y señaló que un rebote leve al subir es normal. "Sin movimiento descendente durante la
subida" (`ascent_reversal`, mayor retroceso hacia abajo del hombro tras el punto más bajo) marcó 2
repeticiones con 0,212 y 0,239 frente al umbral 0,195.

| | Antes | Ahora |
|---|---|---|
| Umbral (≤) | 0,195 (p95 de 30 repeticiones propias) | **0,25** |
| "No cumple" en las 114 sentadillas propias de la base de prueba | 5 | 3 (0,296, 0,326 y 1,648) |
| Datasets públicos | no evaluable (> 12 FPS) | sin cambio |

Advertencia: en el reglamento IPF (edición por definir, no verificada) un rebote simple es
válido, pero el doble rebote o cualquier descenso durante la subida invalidan el intento. Un
umbral más alto tolera también descensos reales pequeños; sigue en estado borrador.
