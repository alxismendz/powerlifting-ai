# Umbrales borrador de las reglas técnicas (2026-12-01)

A pedido del autor se calcularon valores borrador para las 13 reglas y para el contador de
press de banca, con `scripts/calibration/draft_rule_thresholds.py` (políticas fijadas en su
docstring antes de ver los resultados). **No están validados.** Se guardan en cada regla como
`draft_reference` (referencia que el cliente puede dibujar junto a la medida) y **no deciden**:
el umbral activo (`threshold`) sigue en `null`, así que no hay "cumple / no cumple".

No se cita ninguna edición del Reglamento IPF: la edición está por definir.

## Fuentes de referencia (se asumen ejecuciones correctas; no hubo juez)
- **Sentadilla:** 30 repeticiones propias de perfil, grabadas con el Redmi 13 en 5 sesiones
  (`d8a91d77`, `65ec2011`, `9590b2f7`, `1b4aea4e`, `181451f3`; mediana r ≤ 0,35). Excluidas por
  vista: `c086c809`, `8f0a36b5`, `f082de35`. Una sola persona: las repeticiones no son
  independientes, y estas sesiones ya no sirven para validar.
- **Press de banca:** Penn Action, 85 repeticiones en 73 de 140 clips (contador borrador).
- **Peso muerto:** MyDeadlift, 188 repeticiones (1 por video).

## Valores (no aplicados)
| Regla | Borrador | n | p5 | p50 | p95 | Problema |
|---|---|---|---|---|---|---|
| `squat_depth` | > 0 | 30 | −0,439 | −0,247 | −0,155 | Casi todas fallarían: el centro de la cadera no es el pliegue |
| `squat_lockout_start` | ≥ 163 | 30 | 163,8 | 169,8 | 175,3 | ~5 % falla por construcción |
| `squat_lockout_end` | ≥ 165 | 30 | 165,3 | 170,1 | 177,6 | ~5 % falla por construcción |
| `squat_no_downward_movement` | ≤ 0,195 | 30 | 0 | 0 | 0,195 | Piso de ruido de una persona |
| `squat_trunk_inclination` | ≤ 50,9 | 30 | 40,0 | 44,7 | 50,9 | Descriptivo, no de la literatura |
| `bench_lockout` | ≥ 137 | 85 | 137,9 | 164,8 | 179,6 | Circular con el contador (high 135) |
| `bench_elbow_depth` | ≥ 0 | 85 | −0,134 | 0,660 | 1,594 | Criterio IPF sin confirmar |
| `bench_pause` | ≥ 0,31 s | 85 | 0 | 0,166 | 1,267 | Límite de detección, no la definición; Penn no tiene pausa reglamentaria |
| `bench_symmetry` | ≤ 195,6 | 41 | 12,1 | 82,1 | 195,6 | No discrimina; medida poco fiable (brazo oculto) |
| `deadlift_knee_lockout` | ≥ 159 | 188 | 159,0 | 171,5 | 179,2 | 1 repetición por video, sin pruebas con el teléfono |
| `deadlift_hip_lockout` | ≥ 168 | 188 | 168,4 | 178,9 | 180,0 | Ídem |
| `deadlift_shoulders_back` | ≤ 0 | 179 | −0,364 | −0,178 | −0,014 | Casi siempre cumpliría |
| `deadlift_no_downward_movement` | ≤ 0,042 | 188 | 0 | 0 | 0,042 | Puede no servir a 6–8 FPS |

- **Contador de press de banca (borrador, no aplicado):** `high = 135`, `low = 90` (131 clips;
  medianas del mínimo y máximo 56,6° y 167,2°). Sin comparación con totales reales.
- **`pause_max_wrist_speed` (borrador, no aplicado):** 1,41 antebrazos/s, mediana cerca del punto
  crítico en repeticiones sin pausa: la mitad de esas muestras contaría como "inmóvil".
- **Sensibilidad:** sin la sesión `181451f3` (probable repetición falsa de 36 s) los valores de
  sentadilla casi no cambian (163/165; 0,199; 51,6). Que cambien poco no los valida.

## Qué falta para convertir un borrador en umbral
1. Edición del Reglamento IPF confirmada y clasificación de cada regla.
2. Repeticiones revisadas por una persona cualificada (juez o entrenador), con fallos reales.
3. Protocolo fijado antes de grabar, con varias personas (con consentimiento) y sesiones nuevas.
4. Para profundidad: un margen entre el centro articular estimado y el pliegue de la cadera,
   medido contra una referencia.

## Registro completo y nombre en la app (2026-12-02)
Sesiones 76f7c38c y 8eebca8d (perfil, 5 reales): conteo en vivo 5 y 5. Con vista lateral van 4 de 5 sesiones exactas (25 reales, 26 contadas); no es validación.
A pedido del autor, los 13 valores quedan registrados en los `config.yaml` (`draft_reference`),
incluidos `squat_depth` (0,0), `bench_lockout` (137), `bench_pause` (0,31 s) y `bench_symmetry`
(195,6), que antes estaban ocultos. En la app se llaman **"referencia muestral"**: valores obtenidos
de una muestra de repeticiones de referencia, **sin validación externa y sin veredicto**. Las
limitaciones de la columna "Problema" se mantienen en `draft_reference_note` y se muestran junto
a cada valor. En el código interno el estado sigue llamándose `borrador`.

## Activación de 9 umbrales sin validar (2026-12-02, decisión del autor)
El autor eligió activar como umbral (`threshold`, con `threshold_status: borrador`) 9 de los 13
valores: `squat_lockout_start` 163, `squat_lockout_end` 165, `squat_no_downward_movement` 0,195,
`squat_trunk_inclination` 50,9, `bench_elbow_depth` 0,0, `deadlift_knee_lockout` 159,
`deadlift_hip_lockout` 168, `deadlift_shoulders_back` 0,0 y `deadlift_no_downward_movement` 0,042.
Desde ahora la app emite "Corregir"/"Mantener" para ellas, **siempre con la etiqueta "Umbral sin
validar"**. Siguen sin umbral, solo como referencia muestral: `squat_depth`, `bench_lockout`,
`bench_pause` y `bench_symmetry` (motivos en la columna "Problema"). Esta decisión sustituye la
condición 7 del autor solo para esas 9 reglas; los puntos 1–4 de "Qué falta" siguen pendientes.
