# Protocolo de comunicación (versión 1)

## Descubrimiento (opcional)

El teléfono envía `POWERLIFTING_AI_DISCOVER` por UDP broadcast a `255.255.255.255:37020`. El servidor responde por unicast:

```json
{"service": "powerlifting_ai", "name": "LAPTOP-ALEXIS", "port": 8000, "version": "0.2.0", "auth_required": false}
```

Algunas redes (Wi-Fi de universidades o con "aislamiento de clientes") bloquean el broadcast: en ese caso se escribe la IP a mano.

## HTTP

| Método | Ruta | Uso |
|---|---|---|
| GET | `/api/v1/health` | Estado del servidor y del modelo |
| GET | `/api/v1/info` | IP locales, puerto, ruta del WebSocket |
| GET | `/api/v1/exercises` | Ejercicios, reglas y si están configuradas |
| GET | `/api/v1/sessions` | Sesiones registradas |
| GET | `/api/v1/sessions/{id}` | Detalle con repeticiones |
| PUT | `/api/v1/repetitions/{id}/reference` | Etiqueta del entrenador (criterio de referencia) |

Documentación interactiva: `http://IP:8000/docs`. Con `API_TOKEN` definido, enviar la cabecera `X-API-Key`.

## WebSocket `ws://IP:8000/ws/v1/stream[?token=...]`

**1. Inicio (texto, teléfono → servidor):**
```json
{"type": "start", "protocol": 1, "exercise": "squat", "camera": "back", "record": false,
 "client": {"device_id": "android-3fa1c2d9", "platform": "android", "app_version": "0.2.0"}}
```
`exercise`: `squat` | `bench_press` | `deadlift`.
`view` (opcional, desde el 2026-12-16): `lateral` (de perfil) | `frontal` (de frente). Sin `view`
se usa la vista predeterminada del ejercicio (perfil en sentadilla y peso muerto, frente en press de
banca), así que los clientes anteriores siguen igual. Una vista desconocida responde `bad_start`.
Ver `docs/21_vistas_de_camara.md`.

**2. Listo (servidor → teléfono):**
```json
{"type": "ready", "session_id": "…", "pose_backend": "mediapipe", "model": {...},
 "skeleton": ["nose", "left_eye", …], "connections": [["left_shoulder","right_shoulder"], …],
 "counter_enabled": false}
```
Campos añadidos después (compatibles con la versión 1; un cliente antiguo los ignora):
`counter_status` (`desactivado` | `experimental` | `validado`), `counter_arm_s` (espera inicial
del contador en segundos), `recommended_view` (texto de la configuración del ejercicio) y `view`
(vista con la que se analiza la sesión; también se guarda en `summary.view`).

**3. Fotograma (binario, teléfono → servidor):**
```
[uint32 big-endian: N][N bytes JSON {"seq": 12, "ts": 4033, "rotation": 90}][JPEG]
```
`ts`: milisegundos desde que empezó la captura (reloj monotónico del teléfono). `rotation`: grados horarios para poner la imagen vertical.

Campos opcionales de diagnóstico (desde la etapa 6, compatibles con la versión 1): `conv_ms`, tiempo de conversión a JPEG en el teléfono; `rtt_ms`, latencia ida y vuelta del fotograma anterior medida en el teléfono. El servidor los promedia en `summary.diagnostics`.

**4. Resultado (servidor → teléfono), uno por fotograma:**
```json
{"type": "pose", "seq": 12, "ts": 4033, "detected": true, "image": {"w": 480, "h": 720},
 "landmarks": {"right_knee": [0.512, 0.633, 0.98, 0], …},
 "metrics": {"knee_angle": 118.4, "depth_offset": -0.12, …},
 "phase": "excentrica", "reps": 3, "counter_enabled": true,
 "feedback": ["Falta profundidad: la cadera no bajó del nivel de la rodilla"],
 "timing_ms": {"decode": 2.1, "inference": 24.7, "analysis": 0.3, "total": 27.5},
 "completed_rep": {...}}
```
Cada punto: `[x, y, confianza, interpolado]` con x, y normalizados (0–1) sobre la imagen ya girada. `completed_rep` aparece solo en el fotograma en que termina una repetición.
`rep_state` (etapa 6): `reposo`, `en_movimiento`, `zona_critica`, `bloqueo_final`; desde el
2026-12-04 también `esperando`, mientras el contador no se ha armado (espera inicial o inicio en
reposo, ver `docs/14`).

**5. Control:** `{"type":"ping","ts":…}` → `{"type":"pong"}`; `{"type":"stop"}` → `{"type":"summary", …}`.

El resumen incluye `diagnostics`: resolución recibida y procesada, rotaciones, KB por JPEG, fotogramas por segundo recibidos, tiempos medios por etapa (servidor y teléfono) y, por articulación, `seen_rate`, `interpolated_rate` y `confidence_mean`. Se guarda en `training_sessions.summary`.

`record: true` en `start` solicita grabar los puntos clave en `datasets/raw/<sesión>/landmarks.jsonl`; solo se graba si además el servidor tiene `RECORD_LANDMARKS=true`. El teléfono lo envía desde *Ajustes de captura → Grabar puntos clave de la sesión* (requiere consentimiento informado).

**Errores:** `{"type":"error","code":"…","message":"…"}`. Códigos: `bad_start`, `model_missing`, `model_error`, `busy` (fatales), `bad_frame`, `bad_json`, `unknown_type` (no fatales).

## Estabilidad

| Mecanismo | Dónde |
|---|---|
| Un fotograma en vuelo (sin acumulación de latencia) | `cliente_stream.dart` |
| Vigilante: respuesta > 2 s ⇒ fotograma perdido, se continúa | `cliente_stream.dart` |
| Ping WebSocket cada 5 s (detecta conexiones muertas) | `cliente_stream.dart` |
| Reconexión con espera 1-2-4-8-16 s | `cliente_stream.dart` |
| Fotogramas fuera de orden descartados (`skip`) | `stream_session.py` |
| Límite de sesiones simultáneas (`MAX_CONCURRENT_STREAMS`) | `ws_stream.py` |
| Inferencia en hilo aparte (la API sigue respondiendo) | `ws_stream.py` |

Cualquier cambio incompatible del protocolo debe incrementar `PROTOCOL_VERSION` (backend) y `versionProtocolo` (app).
