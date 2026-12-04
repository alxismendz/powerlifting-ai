# Preparación para probar los tres levantamientos (2026-12-04)

A pedido del autor ("necesito que le pongas los umbrales a los ejercicios que faltan … ya quiero
hacer las pruebas de todos los ejercicios"), se completó lo necesario para que la sentadilla, el
press de banca y el peso muerto se puedan probar con el teléfono. **Nada de esto está validado.**
No se cita ninguna edición del Reglamento IPF (sigue por definir).

## 1. Umbrales activados (todos `threshold_status: borrador`, "Umbral sin validar")

Los valores son los borradores ya calculados en `docs/11` (no se calculó ninguno nuevo).

| Elemento | Antes | Ahora | Origen y limitación (docs/11) |
|---|---|---|---|
| Contador de press de banca | desactivado (`null`) | `high 135`, `low 90`, **experimental** | Penn Action, 131 clips; sin comparar con totales reales ni probar con el Redmi 13 |
| `pause_max_wrist_speed` (press) | `null` (pausa no calculada) | 1,41 antebrazos/s | En repeticiones sin pausa, la mitad de las muestras cerca del pecho ya parecen "inmóviles" |
| `bench_lockout` | solo referencia | ≥ 137° | p5 de 85 repeticiones; muy ligado al contador (`high` 135) |
| `bench_pause` | solo referencia | ≥ 0,31 s | Mínimo detectable a ~6,5 FPS; no es la definición de pausa |
| `bench_symmetry` | solo referencia | ≤ 195,6 | p95 de 41 repeticiones; casi nunca falla (no discrimina) |

Con esto el press de banca pasa de **0 a 4 reglas con veredicto** (antes no contaba repeticiones,
así que ninguna regla se evaluaba en la práctica).

**Sigue solo como referencia: `squat_depth`.** Con el centro articular de la cadera, el p95 de
30 repeticiones propias es −0,155: con el umbral geométrico 0,0 casi todas las sentadillas
saldrían "Corregir" aunque fueran profundas. Activarlo queda a decisión del autor.

## 2. Mejoras del contador para las pruebas

- **Estado `esperando`.** Mientras el contador no está armado, `rep_state` vale `esperando` y la
  app lo explica en el panel en vivo ("Colócate … y quédate quieto 2 s").
- **Inicio en reposo (`start_in_rest`).** El contador solo se arma tras ver la posición inicial.
  - **Peso muerto** (`start_in_rest: true`, sin espera): antes, si la persona entraba de pie y se
    agachaba hasta la barra, ese acercamiento contaba como una repetición (pendiente de
    `docs/MANUAL.md` §16, "descartar acercamiento"). Si el video empieza en la barra, el conteo no
    cambia (los videos de MyDeadlift con 1 repetición se cuentan igual).
  - **Press de banca** (`arm_s: 2.0`, `start_in_rest: true`): evita contar el desenganche de la
    barra (codos flexionados en el soporte → brazos extendidos). 2 s es el valor de la sentadilla
    (docs/12); en press de banca **no se ha probado**.
- **Mensaje `ready`:** nuevos campos `counter_arm_s` y `recommended_view` (`docs/03`).
- Pruebas nuevas en `backend/tests/test_arm_wait.py` (acercamiento al peso muerto, desenganche
  del press, estado `esperando`).

## 3. Aviso de vista lateral en la app (pendiente del hilo de interfaz)

La app calcula en vivo `r = ancho de hombros / longitud del torso` (definición de `docs/09`) y su
mediana de los últimos 3 s. En sentadilla y peso muerto, si la mediana supera 0,35, muestra
"La cámara no parece estar de perfil". Es **solo un aviso**: no cambia el conteo ni las reglas.
El límite 0,35 es provisional (una persona, sentadilla). En press de banca no se avisa porque la
vista sigue por definir.

## 4. Cómo probar cada levantamiento

| Ejercicio | Cámara | Antes de empezar | Qué cuenta |
|---|---|---|---|
| Sentadilla | De perfil | De pie, rodillas extendidas, quieto 2 s | Rodilla < 140° y vuelta a ≥ 150° |
| Press de banca | De perfil (vista por definir; la simetría necesita ver ambos brazos) | Desenganchar y sostener la barra con los brazos extendidos 2 s | Codo < 90° y vuelta a ≥ 135° |
| Peso muerto | De perfil | Colocarse en la barra (cadera flexionada) | Cadera > 155° (bloqueo) y vuelta a ≤ 75° (barra en el suelo) |

Registrar en cada sesión el número real de repeticiones para comparar con el conteo, como en la
prueba de sentadilla (docs/12). Para el press de banca y el peso muerto conviene fijar el criterio
**antes** de grabar (por ejemplo, el mismo de la sentadilla: 5 sesiones de 5 repeticiones, ≥ 4
exactas y error total ≤ 2).

## 5. Lo que sigue pendiente
- Validación de los 12 umbrales activos y de los tres contadores (otras personas, juez o
  entrenador, protocolo fijado antes de grabar).
- Edición del Reglamento IPF; si la regla de codos del press existe (E6).
- `squat_depth`: margen entre el centro articular y el pliegue de la cadera.
- Bloqueo compartido entre repeticiones consecutivas de sentadilla (docs/13 §6.2).
- Duración máxima por repetición (docs/13 §6.5).
