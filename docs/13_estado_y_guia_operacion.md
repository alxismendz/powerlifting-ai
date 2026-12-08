# Estado del sistema y guía de operación (2026-12-02)

Informe de lo hecho hasta ahora y guía para retomar el trabajo o diagnosticar fallos
(pensada para el autor y para cualquier asistente que continúe). Hora de la laptop:
UTC−5 (Ecuador). Las rutas son las de la laptop del autor.

## 1. Estado actual (2026-12-02 02:11 UTC)

| Componente | Estado |
|---|---|
| Servidor | `python -m app.main` desde `powerlifting-ai-etapa6\backend`, commit **`8a58358`** (rama `claude/project-thread-v1hi4h`), puerto 8000 en `0.0.0.0`. **Sin autenticación** (`API_TOKEN` vacío). |
| Base de datos | Base de prueba aparte: `powerlifting-ai-etapa6\data\pruebas_etapa6.db`. La original (`powerlifting-ai\data\powerlifting.db`) **no se toca**. |
| Grabación | `RECORD_LANDMARKS=true` → `powerlifting-ai-etapa6\datasets\raw\<sesión>\landmarks.jsonl` (si la app lo pide). |
| Logs | `powerlifting-ai-etapa6\logs\pruebas_etapa6.log` (stdout) y `logs\backend.log`. |
| App en el Redmi 13 | APK **debug** de `cf7bfad` (icono nuevo, textos "Referencia muestral"). SHA-256 `d9260d95…`. La carpeta `mobile` no cambió desde entonces. |
| Contador sentadilla | **`high=150`, `low=140`, espera inicial `arm_s=2,0 s`**, experimental, en prueba prospectiva (§5). |
| Contador peso muerto | `155/75`, experimental, sin espera; desde 2026-12-04 solo se arma en la barra (`start_in_rest`, `docs/14`). Sin pruebas con el teléfono. |
| Contador press de banca | **2026-12-04:** `135/90`, experimental, espera 2 s (`docs/14`). Antes desactivado. |
| Reglas | 9 umbrales **activos sin validar** (`threshold_status: borrador`) y 4 solo como referencia (§4). |

## 2. Rutas

| Qué | Ruta |
|---|---|
| Repo principal (etapa 5, `.env`) | `C:\Users\dania\Desktop\tesis\powerlifting-ai` |
| Worktree del servidor (etapa 6) | `C:\Users\dania\Desktop\tesis\powerlifting-ai-etapa6` (HEAD separado) |
| Python del backend | `powerlifting-ai\backend\.venv\Scripts\python.exe` |
| Modelo de pose | `powerlifting-ai-etapa6\models\pose\pose_landmarker_full.task` |
| Flutter | `C:\dev\flutter\bin\flutter.bat` |
| adb | `%LOCALAPPDATA%\Android\Sdk\platform-tools\adb.exe`; Redmi 13 = `hymzgqukayuow4if` |
| Paquete Android | `com.utn.powerliftingai.powerlifting_ai_movil` |
| Red | Laptop `192.168.100.178` (Wi-Fi, perfil Privado); teléfono `192.168.100.8`. La IP puede cambiar. |

## 3. Cómo operar

### Condiciones del autor (vigentes)
1. No mostrar ni copiar valores del `.env` (en especial `API_TOKEN`); cargarlos solo en el proceso del servidor.
2. Base de prueba aparte; nunca escribir en la base original.
3. No cambiar umbrales ni activar veredictos sin decisión explícita del autor (la opción B, §4, fue decisión suya).
4. Instalar el APK con `adb install -r` (autorizado); **nunca desinstalar**.
5. No reiniciar el servidor sin petición del autor; no forzar el cierre si no lo autoriza.
6. Informar antes de cambios que afecten la arquitectura o los datos originales.

### Iniciar el servidor
Comprobar antes que el puerto 8000 esté libre. Lanzar con un pequeño script de Python
(con el `python.exe` del venv) que:
1. lee `powerlifting-ai\.env` con `dotenv_values` y copia sus variables **solo** al entorno del proceso hijo (sin imprimirlas);
2. sobrescribe `DATABASE_URL=sqlite:///C:/Users/dania/Desktop/tesis/powerlifting-ai-etapa6/data/pruebas_etapa6.db` y `RECORD_LANDMARKS=true`;
3. ejecuta `python -m app.main` con `cwd=powerlifting-ai-etapa6\backend`, salida a `logs\pruebas_etapa6.log` (modo añadir) y `creationflags=DETACHED_PROCESS | CREATE_NEW_PROCESS_GROUP`.

El lanzador queda como padre del servidor (dos procesos `python.exe`); el que escucha en el
puerto es el hijo.

### Verificar
- Salud: `GET http://127.0.0.1:8000/api/v1/health` (la ruta `/health` no existe → 404).
- Desde el teléfono (sin enviar credenciales):
  `adb -s hymzgqukayuow4if shell "(printf 'GET /api/v1/health HTTP/1.0\r\nHost: 192.168.100.178\r\n\r\n'; sleep 2) | toybox nc -w 5 192.168.100.178 8000"`
  (sin el `sleep 2`, `nc` puede cerrar antes de recibir la respuesta).
- Configuración cargada: `GET /api/v1/exercises` y `GET /api/v1/info` (`auth_required`).
- Datos: abrir la base en modo lectura (`file:...?mode=ro`).

### Detener el servidor de forma ordenada
El hijo tiene consola propia oculta (`conhost`). Un script auxiliar hace `FreeConsole()`,
`AttachConsole(<PID>)`, comprueba con `GetConsoleProcessList` que solo estén el servidor y
el auxiliar, ignora `SIGBREAK` y envía `GenerateConsoleCtrlEvent(CTRL_BREAK_EVENT, 0)`.
Uvicorn registra `Application shutdown complete`. El auxiliar termina con código
-1073741510 (también recibe la señal): no afecta. **No usar `taskkill /F` sin permiso.**

### Cambiar de versión del servidor
El servidor relee `config.yaml` **en cada sesión**, pero el código Python queda en memoria.
Por eso: detener → `git checkout --detach <commit>` en el worktree → iniciar. No cambiar el
worktree con el servidor en marcha si cambia el código o el formato de `config.yaml`
(p. ej. un campo nuevo rompería las sesiones nuevas).

### App
- Compilar: `flutter test`, `flutter analyze` (16 avisos informativos de `material.dart`, sin errores), `flutter build apk --debug` en `mobile\`.
- Instalar: `adb install -r`, verificar el SHA-256 del APK instalado (`pm path` + `sha256sum`), abrirla y comprobar que el PID sigue igual a los 10–12 s y que no hay entradas nuevas en `logcat -b crash`. Si falla, reinstalar el APK anterior.
- **Release:** la primera falló al abrirse (R8 quitó el constructor de `WorkDatabase_Impl`). Hay reglas en `proguard-rules.pro` (Room, ML Kit, InputMerger), pero **la release corregida no se ha instalado ni probado**: usar debug.
- Para no alterar las medidas de FPS, no compilar mientras el autor graba.

## 4. Configuración de reglas (opción B, decisión del autor 2026-12-02)

| Ejercicio | Umbrales activos sin validar | Solo referencia muestral |
|---|---|---|
| Sentadilla | bloqueo inicial ≥ 163°, final ≥ 165°, sin descenso ≤ 0,195, tronco ≤ 50,9° | profundidad 0,0 |
| Press de banca | profundidad del codo ≥ 0,0 | bloqueo 137, pausa 0,31, simetría 195,6 |
| Peso muerto | rodilla ≥ 159°, cadera ≥ 168°, hombros ≤ 0,0, sin descenso ≤ 0,042 | — |

Origen: `docs/11` (percentiles de repeticiones propias del Redmi 13, Penn Action y
MyDeadlift). **No validados.** La edición del Reglamento IPF está por definir: las fuentes se
muestran como "edición por definir (referencia NO verificada)".

**Actualización 2026-12-04 (`docs/14`):** a pedido del autor se activaron también, sin validar,
`bench_lockout` ≥ 137, `bench_pause` ≥ 0,31 s (con `pause_max_wrist_speed` 1,41) y
`bench_symmetry` ≤ 195,6. Quedan 12 umbrales activos sin validar; solo `squat_depth` sigue como
referencia muestral.

## 5. Contador de sentadilla: resultados y prueba en curso

Sesiones laterales propias, 5 repeticiones reales por sesión (según el autor):

| Sesión (UTC) | Config. en vivo | En vivo | Comentario |
|---|---|---|---|
| `1b4aea4e` 21:34 | 160 | 5 | |
| `181451f3` 21:40 | 160 | 6 | repetición falsa de 35,8 s |
| `1b8593b3` 00:52 | 160 | 5 | |
| `76f7c38c` 01:03 | 160 | 5 | |
| `8eebca8d` 01:04 | 160 | 5 | con 150 sin espera contaba 8 (movimientos al colocarse) |
| `4c34342f` 01:27 | 160 | 3 | repeticiones poco profundas (81–90°), detección 70 % |
| `34445d60` 01:28 | 160 | 2 | unió repeticiones; con 150 cuenta 5 |
| `5550a6b3` 01:43 | 160 | 5 | |
| `a81b8633` 01:43 | 160 | 5 | |
| `76dbbf4a` 02:08 | 160 | 5 | grabada antes de instalar 150 + 2 s; no cuenta para el criterio |

Otras: `d8a91d77` (protocolo v1, 5/5 sin conexión), `9590b2f7`, `8f0a36b5` (diagonal, 4/5),
`f082de35` (5 frontal + 5 lateral), `c086c809` (frontal), `65ec2011` (9 flexiones laterales;
total real dudoso, excluida).

Reproducción sin conexión (`docs/12`, 11 sesiones): 160 sin espera 8/11 (error 6);
160 + 2 s 7/11 (error 11, **no superó** el criterio fijado); **150 + 2 s 10/11 (error 2,
exploratorio)**.

**Prueba prospectiva en curso** (criterio fijado por el autor el 2026-12-02 02:10 UTC, antes
de grabar): instalada **02:11:35 UTC** (`8a58358`). Cuentan las **5 primeras sesiones nuevas**
de 5 repeticiones laterales grabadas después de esa hora. Éxito: **≥ 4 exactas y error
total ≤ 2**. Registrar el resultado sea cual sea; no cambiar parámetros durante la prueba.

### Resultado de la prueba prospectiva (2026-12-02, registrado al terminar)
Primeras 5 sesiones laterales tras la instalación (5 repeticiones reales cada una, según el
autor; sin video):

| # | Sesión (UTC) | Vista r | En vivo | Error | FPS |
|---|---|---|---|---|---|
| 1 | `a83b64d3` 02:18 | 0,082 | 5 | 0 | 8,77 |
| 2 | `f090d4d0` 02:21 | 0,180 | 5 | 0 | 6,55 |
| 3 | `c3d28088` 02:22 | 0,078 | 5 | 0 | 7,17 |
| 4 | `c57a1d42` 02:23 | 0,097 | 5 | 0 | 6,30 |
| 5 | `f429f10f` 02:23 | 0,137 | 5 | 0 | 7,25 |

**Superada: 5/5 exactas, error total 0** (criterio: ≥ 4 exactas y error ≤ 2). Sesión extra
fuera de la prueba: `b11e12f2` 02:25 → 5. Limitaciones: una persona, misma sala y cámara,
sin video ni juez; el total real lo informa el autor. No valida el contador en general
(otras personas, vistas, velocidades, cargas).

## 6. Problemas conocidos y pendientes

1. **Seguridad:** sin autenticación, HTTP sin cifrar, CORS `*`. En Windows hay reglas
   entrantes para `python.exe` en redes **públicas**: revisar antes de usar otra red. El
   token, si se activa, viaja en la URL del WebSocket (podría quedar en logs).
2. **Ventana de bloqueo compartida:** el bloqueo final de una repetición y el inicial de la
   siguiente pueden usar la misma medida; un solo momento puede generar dos "no cumple"
   (p. ej. `76dbbf4a`, 161,7° en rep. 4 final y rep. 5 inicial).
3. **Umbral del tronco (p95 propio):** por construcción, ~5 % de repeticiones normales lo
   superan; no es criterio reglamentario.
4. **FPS:** 4,5–8 FPS. El servidor tarda ~14–16 ms (con la laptop conectada y plan
   "Performance"; con batería y "Silent" subió a 36–41 ms). El cuello de botella es la
   conversión a JPEG en el teléfono (55–126 ms). Falta comparar el panel en vivo plegado
   frente a desplegado.
5. **El contador no comprueba la vista lateral** y no tiene duración máxima por repetición.
6. **Validación pendiente:** una sola persona, sin video ni juez; las referencias y umbrales
   salen de datos ya explorados. Hace falta un protocolo fijado antes de grabar, con otras
   personas (con consentimiento) y revisión independiente.
7. **Release** sin probar tras las reglas de R8; firma con clave debug.
8. Integración: los cambios de la rama `claude/project-thread-v1hi4h` se integran en
   `etapa-6/continuacion` desde la nube.

## 7. Si algo falla

| Síntoma | Qué revisar |
|---|---|
| La app no conecta | IP actual de la laptop, misma Wi-Fi, perfil Privado, `GET /api/v1/health` desde el teléfono (comando de §3). |
| Inferencia > 30 ms | ¿Laptop con batería o plan "Silent"? Conectar el cargador y usar "Performance". |
| Sesiones nuevas fallan al iniciar | ¿Se cambió el worktree sin reiniciar? Ver `pruebas_etapa6.log`. |
| La app se cierra al abrir | `adb logcat -b crash -d`; reinstalar el APK debug anterior con `install -r`. |
| Conteo raro | Vista (r = ancho de hombros / torso, mediana ≤ 0,35 es lateral), duración y mínimo de rodilla por repetición en la base; `landmarks.jsonl` para reproducir sin conexión. |
| Excepción al cerrar WebSocket | Corregida en `a997d70`; si reaparece, revisar `ws_stream.py`. |
