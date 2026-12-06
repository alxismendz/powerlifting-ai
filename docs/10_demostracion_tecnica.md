# Demostración técnica: conexión y estado real del sistema

Estado al 2026-12-01 (laptop con Windows 11 y Redmi 13). Código: `36ce05c`, que solo
cambia documentación respecto a `03b9870`. Los umbrales siguen en `null` y no hay
veredictos técnicos activos. La edición del Reglamento IPF **está por definir**: este
documento no asume ninguna.

## 1. Requisitos de conexión

| Requisito | Detalle | Comprobado el 2026-12-01 |
|---|---|---|
| Misma red Wi-Fi | Laptop y teléfono en la misma red, sin aislamiento de clientes | Sí: HTTP 200 desde el teléfono |
| Perfil de red | Wi-Fi marcada como **Privada** en Windows | Sí |
| API | TCP 8000 permitido en redes privadas (`scripts\allow_firewall.ps1`) | Regla activa y acceso correcto |
| Descubrimiento | UDP 37020 (opcional: se puede escribir la IP) | Regla y servicio activos; el botón **Buscar servidor** no se probó |
| Dirección | IP Wi-Fi **actual** de la laptop y puerto 8000. Puede cambiar: revisarla antes de cada demostración. No usar las IP de WSL o de adaptadores virtuales | Sí |
| Modelo | `models\pose\pose_landmarker_full.task` | Sí: `model.ready = true` |
| Datos | `DATABASE_URL` con una base de prueba, nunca la original | Sí: la base original no cambió tras el reinicio |
| Grabación | `RECORD_LANDMARKS=true` **y** "Grabar puntos clave de la sesión" en la app. Requiere consentimiento | Sí con el servidor anterior; falta repetirlo tras el reinicio |
| Energía | La laptop no debe suspenderse | Sin suspensiones en la revisión de las 14:51 (hora local) |

El USB solo se usó para instalar y diagnosticar con adb. El video viaja por Wi-Fi. Falta
probar una sesión con el USB desconectado.

**Seguridad.** `API_TOKEN` está vacío, así que no hay autenticación, y HTTP/WS no van
cifrados. Usar solo una Wi-Fi privada de confianza y detener el servidor al terminar.
En esta laptop también hay reglas entrantes de Windows para `python.exe` en redes públicas.
No asumir que el acceso se limita a redes privadas: revisar esas reglas antes de usar otra
red. Si se activa el token, la app lo envía en la URL del WebSocket y podría quedar en los
logs; resolverlo antes de usarlo.

### Lista previa a la demostración

1. Comprobar la red, el perfil Privado y la IP Wi-Fi actual.
2. Abrir `http://<IP>:8000/api/v1/health` en el teléfono. Debe mostrar `status: ok` y
   `model.ready: true`. La ruta `/health` no existe (404).
3. Abrir la app: se conecta sola (último servidor, descubrimiento UDP o barrido de la Wi-Fi) y
   muestra "Conectado al sistema". Solo si falla, en Ajustes > Soporte técnico se puede escribir
   la dirección a mano. "Conectado" solo confirma HTTP, no el envío de video.
4. Hacer una sesión corta de prueba y finalizarla desde la app.
5. Comprobar los resultados: fotogramas mayores que 0 y pose detectada. Si se grabó,
   comprobar que exista `datasets\raw\<sesión>\landmarks.jsonl`.
6. Colocar el teléfono fijo y de lado, con todo el cuerpo y los pies visibles. Elegir la
   cámara antes de empezar y no cambiarla durante las repeticiones.

## 2. Estado de las funciones

**Verificada** significa que funcionó en las condiciones indicadas. **No significa** que
se haya validado su precisión.

### Verificadas (funcionamiento)

| Función | Evidencia | Límite |
|---|---|---|
| Servidor y acceso por Wi-Fi | HTTP 200 desde la laptop y el teléfono tras el reinicio | Una red y un teléfono |
| Cámara → WebSocket → pose → resumen | Sesión `65ec2011…`: 382 fotogramas recibidos y procesados | APK debug (`03b9870`) y servidor `c144ca5`. **Falta repetirla con el APK release y el servidor actual** |
| Detección de pose | `detection_rate` de 82,5 a 94,0 % en las cinco sesiones largas | Detectar la pose no mide su precisión |
| Grabación de puntos | Cuatro sesiones grabadas, sin saltos en la secuencia | Los fotogramas descartados antes de enviarse no tienen número de secuencia |
| Base de datos y diagnóstico | Sesiones y resúmenes guardados en la base de prueba | — |
| Aviso de conteo desactivado | Visible en la pantalla de resultados | — |
| Pruebas automáticas | 65 del backend y 11 de Flutter aprobadas en `03b9870`; ruff sin observaciones | Las del backend usan una pose simulada. `flutter analyze` da 9 avisos informativos |

### Experimentales

| Función | Resultado | Por qué es experimental |
|---|---|---|
| Conteo de sentadilla **sin conexión** (160/140) | Protocolo v1: **5/5** en una sesión. Prueba anterior en diagonal: **4/5, no superada** (`docs/09`) | Una persona y una sola sesión del protocolo. No combinar los resultados en un porcentaje. El contador en vivo está desactivado |
| Comprobación de vista lateral (r ≤ 0,35) | Válida en la sesión del protocolo v1 | Límite definido con pocos datos; no está en la app |
| Ángulos y otras variables en 2D | Se calculan y se guardan | Dependen de la vista; sin comparación con una referencia |
| Conversión solapada de JPEG | Cuatro sesiones anteriores: 5,54–7,05 FPS. Una nueva: 8,14 FPS | Sin comparación controlada. No atribuir toda la diferencia al cambio ni afirmar que bastan para medir profundidad o tempo |
| APK release | Compilado con la firma debug. **Se cerraba al abrirse** (R8 eliminó el constructor de `WorkDatabase_Impl`; 2026-12-01). Corrección con regla de R8 en `proguard-rules.pro`, pendiente de compilar y probar | **No usarlo en la demostración.** Usar el APK debug (`03b9870`, SHA-256 `2212ba6e…`), que se abre y completó sesiones reales |

### Pendientes de validación o definición

| Elemento | Estado |
|---|---|
| Conteo en vivo | **Sentadilla (160/140) y peso muerto (155/75) activados como experimentales** el 2026-12-01 a pedido del autor (`counter_status: experimental`). Press de banca sigue desactivado (sin datos). Ningún contador está validado |
| Reglas técnicas: 5 de sentadilla, 4 de press de banca y 4 de peso muerto | 2026-12-02: 9 activas como "Umbral sin validar" (decisión del autor, docs/11); 4 solo como referencia muestral. Ninguna validada |
| Criterios reglamentarios | Edición del Reglamento IPF por definir. Las referencias de los `config.yaml` no están verificadas y no deben presentarse como definitivas |
| Press de banca y peso muerto con el teléfono | Sin sesiones revisadas en la base de prueba |
| Precisión de ángulos, profundidad y tempo | Falta una medición de referencia |
| Otras personas, cámaras y lugares | Sin evaluar; requiere consentimiento |
| `phone_lost_frames` y `phone_stale_dropped_frames` | Implementados; falta comprobarlos en una sesión con el servidor actual |
| Cierre del WebSocket ante una desconexión (`a997d70`) | Corregido y con prueba automática; falta comprobarlo con el teléfono |
| Reconexión Wi-Fi y cambio de cámara con la cola nueva | Faltan pruebas con el teléfono |

## 3. Guion para una demostración honesta

1. Mostrar el estado del servidor y la conexión del teléfono.
2. Iniciar una sesión lateral de sentadilla y mostrar el esqueleto, los FPS y la latencia.
3. Finalizar y mostrar los fotogramas, la detección de pose y el aviso de que el conteo
   está desactivado. **El "0" no es el resultado de un conteo.**
4. Mostrar el diagnóstico guardado. Si se grabó con consentimiento, mostrar también los puntos.
5. Presentar el análisis sin conexión como experimental, con el **5/5 y el 4/5**.
6. Explicar las limitaciones y qué falta antes de activar los veredictos.

**No afirmar** que el sistema valida la técnica, aplica el Reglamento IPF, mide la
profundidad con precisión o cuenta repeticiones en vivo.

## 4. Comprobación pendiente tras el reinicio

Completar con una sesión del APK **debug** (`03b9870`) y el servidor actual (la release falla al abrirse). No marcar como verificado
nada que no conste en los logs, la base o la grabación.

| Comprobación | Evidencia necesaria | Resultado |
|---|---|---|
| WebSocket | Conexión aceptada y sesión iniciada y finalizada, sin excepciones | Pendiente |
| Cámara | Fotogramas recibidos > 0, tamaño y rotación registrados | Pendiente |
| Landmarks | Archivo con puntos detectados y tantas líneas como fotogramas procesados, sin saltos de secuencia | Pendiente |
| Contadores del teléfono | Valores guardados en `summary.diagnostics`, comparados con los de la pantalla | Pendiente |
| Datos originales | Base original sin cambios | Pendiente tras la sesión |
