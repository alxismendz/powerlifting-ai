# Espera inicial del contador de sentadilla (`arm_s`)

**Estado:** implementada y **desactivada** (`arm_s: 0.0` en `squat/config.yaml`). No se usa
en el servidor hasta que el autor lo decida.

## Qué hace
`RepetitionCounter` solo se arma cuando la señal del contador (ángulo de rodilla) pasa
`arm_s` segundos seguidos en la zona de reposo (`>= high`). Antes de armarse no empieza
ninguna repetición, para no contar los movimientos al colocarse. Un fotograma sin señal
reinicia la espera. `arm_s = 0` conserva el comportamiento anterior.

## Prueba sin conexión (2026-12-02)
Fijado **antes** de ver los resultados: `arm_s = 2,0 s` con `high = 160`; éxito si ninguna
sesión empeora respecto del contador actual.

Datos: grabaciones laterales propias del Redmi 13 (`landmarks.jsonl`, sin volver a
suavizar), una persona, 5 repeticiones reales por sesión según el autor, sin video ni juez.
Se excluye `65ec2011` (el autor indicó 5, pero sus 9 flexiones son laterales y regulares;
total real dudoso). Con `high = 160` y sin espera, la reproducción coincide con el conteo en
vivo de las 8 sesiones que lo tenían activo.

| Sesión | En vivo | 160 / 0 s | 150 / 0 s | 155 / 0 s | 160 / 2 s | 150 / 2 s | 155 / 2 s |
|---|---|---|---|---|---|---|---|
| d8a91d77 | — | 5 | 5 | 5 | **0** | 5 | 5 |
| 9590b2f7 | — | 5 | 5 | 5 | 5 | 5 | 5 |
| 1b4aea4e | 5 | 5 | 5 | 5 | 5 | 5 | 5 |
| 181451f3 | 6 | 6 | 6 | 6 | 5 | 5 | 5 |
| 1b8593b3 | 5 | 5 | 5 | 5 | 5 | 5 | 5 |
| 76f7c38c | 5 | 5 | 5 | 5 | 5 | 5 | 5 |
| 8eebca8d | 5 | 5 | 8 | 7 | **4** | 5 | 5 |
| 4c34342f | 3 | 3 | 3 | 3 | 3 | 3 | 3 |
| 34445d60 | 2 | 2 | 5 | 4 | 2 | 5 | 4 |
| 5550a6b3 | 5 | 5 | 5 | 5 | 5 | 5 | 5 |
| a81b8633 | 5 | 5 | 5 | 5 | 5 | 5 | 5 |
| **Exactas (11)** | | 8 | 8 | 7 | 7 | **10** | 9 |
| **Error total** | | 6 | 6 | 6 | 11 | **2** | 3 |

* **Prueba fijada (160 + 2 s): no superada.** Empeora `d8a91d77` (en esa sesión la rodilla
  de pie casi nunca pasa 2 s seguidos por encima de 160°; se arma a los 29,8 s) y
  `8eebca8d` (5 → 4).
* **150 + 2 s** obtiene 10/11 (error total 2): la espera elimina los 3 movimientos al
  colocarse que 150 contaba en `8eebca8d`. Es un resultado **exploratorio**: se eligió
  viendo estos mismos datos (dos parámetros), con una persona y sin juez. Debe probarse
  con sesiones nuevas, con el criterio fijado antes de grabar.
* Ninguna variante corrige `4c34342f` (repeticiones poco profundas, detección baja).

Script: reproducción con las clases del servidor sobre `landmarks.jsonl` (solo lectura).

## Prueba prospectiva con 150 + 2 s
Instalada el 2026-12-02 02:11:35 UTC (`8a58358`). Criterio fijado por el autor antes de grabar: 5 sesiones nuevas de 5, al menos 4 exactas y error total <= 2. Resultado: **5/5 exactas, error total 0** (detalle en `docs/13`).
