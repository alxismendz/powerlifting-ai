# 21. Vistas de cámara: de perfil y de frente (experimental)

Estado (16-dic-2026): implementado en el servidor, la app y el panel.
**Pendiente de probar con el Redmi 13.** Las vistas nuevas son
**experimentales**: su contador no está calibrado y sus medidas nuevas no
juzgan (umbral `null`).

## 1. Qué cambió

Antes cada ejercicio tenía una sola vista: sentadilla y peso muerto de perfil,
press de banca de frente. Ahora cada ejercicio tiene las dos. La persona elige
la vista en la app ("Vista de la cámara": **De perfil** / **De frente**).

| Ejercicio | De perfil | De frente |
|---|---|---|
| Sentadilla | la de siempre (`config.yaml`) | **nueva** (`config_frontal.yaml`) |
| Peso muerto | la de siempre (`config.yaml`) | **nueva** (`config_frontal.yaml`) |
| Press de banca | **nueva** (`config_lateral.yaml`) | la de siempre (`config.yaml`) |

Si un cliente no envía la vista (versiones anteriores de la app, el cliente
web, scripts), el servidor usa la de siempre. Nada cambia para ellos.

## 2. Por qué cada vista mide cosas distintas

Una sola cámara 2D solo ve bien lo que ocurre en el plano de la imagen.

- **De perfil** se ve la flexión: rodilla, cadera, codo, tronco, profundidad.
  No se ve si las rodillas van hacia dentro.
- **De frente** se ve lo lateral: rodillas hacia dentro o hacia fuera,
  hombros, cadera o barra inclinados, cadera desplazada a un lado. **No se ve
  la flexión** de rodilla ni de cadera (el muslo apunta a la cámara). Por eso
  de frente no hay reglas de bloqueo de rodillas o cadera.

## 3. Medidas nuevas

### Sentadilla y peso muerto, de frente

| Variable | Qué es |
|---|---|
| `hip_height` | Altura de la cadera sobre los tobillos, en longitudes de pierna (rodilla–tobillo). De pie ≈ 2. **Señal del contador.** |
| `knee_frontal_angle_left/right` | Ángulo cadera–rodilla–tobillo de cada pierna visto de frente. 180° = alineados. Se dibuja sobre cada rodilla. |
| `knee_valgus` | Ángulo de proyección en el plano frontal (FPPA) de la rodilla que más se desvía. + = hacia dentro. |
| `knee_width_ratio` | Separación de rodillas / separación de tobillos. < 1 = rodillas más juntas que los pies. |
| `shoulder_tilt`, `hip_tilt` | Inclinación de la línea de hombros y de cadera respecto a la horizontal. |
| `bar_tilt` (peso muerto) | Inclinación de la recta entre muñecas (aprox. barra). |
| `hip_shift` | Distancia horizontal del centro de la cadera al centro de los pies, en anchos de cadera. |

Reglas de referencia, sin veredicto: rodillas hacia dentro, separación de
rodillas, hombros/cadera/barra nivelados, cadera centrada, profundidad
aproximada (sentadilla) y sin descenso de la barra (peso muerto).

### Press de banca, de perfil

Se mide el brazo del lado de la cámara (no hay simetría entre brazos).

| Variable | Qué es |
|---|---|
| `elbow_angle` | Ángulo hombro–codo–muñeca del brazo cercano. **Señal del contador.** |
| `forearm_inclination` | Inclinación del antebrazo respecto a la vertical (0° = vertical). |
| `elbow_below_shoulder` | Codo respecto al hombro, igual que de frente. |
| `bar_horizontal_travel` | Recorrido horizontal de la muñeca (barra) en la repetición. |

Bloqueo de codos (137°), codos al nivel del hombro (0,0) y pausa (0,31 s)
usan **los mismos umbrales en borrador** que de frente, porque miden lo mismo.
Siguen sin validar y no se han probado de perfil. Antebrazo vertical y
trayectoria de la barra son de referencia, sin veredicto. Pies y cadera se
miden igual que antes (de perfil se ven mejor).

## 4. Contador de las vistas nuevas (experimental, sin calibrar)

- **Sentadilla de frente**: `hip_height` 1,80 / 1,60, espera de 2 s de pie.
- **Peso muerto de frente**: `hip_height` 1,85 / 1,70, empieza en la barra y
  cuenta al llegar arriba (igual que de perfil).
- **Press de banca de perfil**: igual que de frente (codo 135° / 90°).

Los valores de frente salen de una **derivación geométrica**, no de una
medida: con muslo ≈ pierna, de pie ≈ 2,0; rodilla a 140° ≈ 1,87; paralelo ≈
1,1; en la barra del peso muerto ≈ 1,4–1,7. Se dejó margen para el ruido y
para personas con el muslo más corto en la imagen. Solo segmentan
repeticiones; no son criterios técnicos.

## 5. Cómo colocar la cámara de frente

Delante de la persona, centrada, nivelada, a la altura de la cadera, con todo
el cuerpo (y la barra en el peso muerto) dentro del encuadre. La app avisa si
la cámara parece estar de perfil (límite provisional `r` ≤ 0,35 de docs/09).

## 6. Qué falta para dejar de ser experimental

1. Grabar series de frente (sentadilla y peso muerto) y de perfil (banca) con
   el Redmi 13, como en docs/09 y docs/12.
2. Comprobar el conteo con `scripts/analyze_video.py --view frontal` o
   reproduciendo `landmarks.jsonl`, y ajustar los umbrales del contador.
3. Calibrar las medidas de referencia con repeticiones correctas propias
   (p. ej. percentil 95, como en docs/11) y decidir con el autor si alguna
   pasa a tener veredicto.

## 7. Archivos

- `backend/core/biomechanics/frontal.py`: geometría del plano frontal.
- `backend/core/exercises/<ejercicio>/config_<vista>.yaml`,
  `metrics_<vista>.py`, `features_<vista>.py`.
- `backend/core/exercises/registry.py`: ejercicio → vista → archivos.
- Protocolo: campo `view` en `start` y en `ready` (docs/03).
- App: selector en la pantalla de inicio; `catalogo_metricas.dart` con las
  variables por vista; aviso de vista en `vista_camara.dart`.
- Panel: nombre de la sesión con la vista y gráfica de la señal correcta.
- Pruebas: `backend/tests/test_camera_views.py`,
  `mobile/test/vistas_camara_test.dart`.
