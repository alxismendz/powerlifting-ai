# Etapa 6: cambios del 01/12/2026 y pruebas en el Redmi 13

Rama `etapa-6/continuacion`, creada desde `etapa-5/refactor` (`63a97e1`). Diagnóstico
previo: errores E1–E6. Los umbrales del contador y de las reglas siguen en `null`.

## Cambios

| Id | Problema | Solución | Archivos |
| --- | --- | --- | --- |
| — | Cambio local sin commit: respuesta tardía tomada como actual | Filtrar `pose`/`skip` por `seq` del fotograma en vuelo | `mobile/lib/red/cliente_stream.dart` |
| — | Sin forma de verificar una sesión real sin ver el teléfono | `summary.diagnostics`: resolución, rotación, KB por JPEG, fps recibidos, tiempos por etapa, visibilidad por articulación | `backend/app/services/diagnostics.py`, `stream_session.py` |
| E1 | El teléfono nunca pedía grabar landmarks | Ajuste "Grabar puntos clave de la sesión" (requiere `RECORD_LANDMARKS=true`) | `ajustes_conexion.dart`, `pantalla_conexion.dart`, `cliente_stream.dart` |
| E2 | Aviso con ruta `backend/app/exercises` inexistente | Ruta `backend/core/exercises` | `pantalla_sesion_remota.dart` |
| — | No se sabía dónde se pierde el tiempo | El teléfono envía `conv_ms` y `rtt_ms` (opcionales, protocolo v1) | `protocolo.dart`, `protocol.py` |
| E3 | Ruido amplificado al normalizar por la longitud del mismo fotograma | `ReferenceLength` (mediana de 30 longitudes) | `kinematics.py`, métricas de los 3 ejercicios |
| E4 | Lado izquierdo/derecho alternaba por fotograma | `SideSelector` con histéresis | `kinematics.py`, métricas de los 3 ejercicios |
| E5 (P1) | Bloqueo medido en el cruce del umbral | Ventanas `pre_window_s`/`post_window_s`; estado `rep_state`; tempo; repetición pendiente evaluada al cerrar | `phases.py`, `segmentation.py`, `base.py`, `features.py`, `config.yaml`, `ws_stream.py` |
| E6 | Regla de codos en banca sin fuente verificable | Nota en `config.yaml`; no se elimina | `bench_press/config.yaml` |
| Etapa 6 | Sin análisis fuera de línea | `core/offline.py` y `scripts/analyze_video.py` (video o `landmarks.jsonl`) | nuevos |
| Interfaz | Sin consulta de sesiones anteriores | Pantalla "Historial de sesiones" con detalle de reglas y diagnóstico | `pantalla_historial.dart`, `sesion_registrada.dart`, `cliente_api.dart` |

Compatibilidad: el protocolo sigue en la versión 1. Un teléfono con la versión anterior
funciona con el servidor nuevo (sin grabación ni tiempos del teléfono), y el teléfono nuevo
funciona con un servidor anterior (ignora `conv_ms`, `rtt_ms` y `rep_state`).

No se modificaron dependencias, `.env`, la base de datos ni los modelos.

## Pruebas automatizadas (Linux, 01/12/2026)

| Prueba | Resultado |
| --- | --- |
| `pytest` (Python 3.13) | 48 aprobadas, 0 fallidas, 0 `xfail` (antes 33 + 1 `xfail`) |
| `ruff check` | Sin observaciones |
| `flutter analyze` (Flutter 3.47.2) | No issues found |
| `flutter test` | 6 aprobadas |
| MediaPipe real, video de prueba con una persona | 60/60 fotogramas con pose; esqueleto alineado en el video anotado |
| Servidor con MediaPipe + cliente WebSocket (imagen girada 90°, `record: true`) | 60/60 con pose; rotación y tamaños correctos en el diagnóstico; grabación y su reanálisis correctos |

Estas pruebas no usan el teléfono: no demuestran el comportamiento de la cámara del Redmi 13.

## Pruebas que debe hacer en el Redmi 13

Requisitos: backend actualizado y reiniciado (`scripts\run_backend.bat`), APK nuevo
(`flutter run` o `flutter build apk`). Para la prueba 4, agregar `RECORD_LANDMARKS=true` al
`.env` antes de reiniciar el servidor.

1. **Sesión de 30 s de sentadilla, vista lateral, cámara trasera.** Anotar qué muestra la
   barra superior (fps, ms, JPEG ms) y tomar una captura con el esqueleto visible.
   Esperado: esqueleto sobre la persona, de pie, sin espejo.
2. **Historial.** Abrir "Historial de sesiones", tocar la sesión de la prueba 1 y tomar una
   captura del diagnóstico. Esperado: rotación 90°, fps recibidos y tiempos del teléfono.
3. **Cámara frontal.** Cambiar de cámara durante la sesión. Esperado: esqueleto espejado
   igual que la imagen.
4. **Grabación.** Activar "Grabar puntos clave de la sesión" en Ajustes, hacer 3 sentadillas
   y finalizar. Esperado: carpeta `datasets\raw\<sesión>\landmarks.jsonl`. Luego:
   `python scripts\analyze_video.py datasets\raw\<sesión>\landmarks.jsonl --exercise squat`
5. **Video grabado.** Grabar con el teléfono un video lateral de 3–5 sentadillas, copiarlo
   a la laptop y ejecutar:
   `python scripts\analyze_video.py video.mp4 --exercise squat --annotate`
   Esperado: `datasets\processed\<video>\annotated.mp4` con el esqueleto alineado.
6. **Reconexión.** Con la sesión activa, apagar el Wi-Fi del teléfono 5 s y volver a
   encenderlo. Esperado: "Reconectando..." y luego "Conectado". Nota: el servidor abre una
   sesión nueva (el conteo se reinicia).
