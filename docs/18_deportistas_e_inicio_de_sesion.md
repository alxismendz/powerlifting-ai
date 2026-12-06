# 18. Deportistas: cuentas, inicio de sesión e historial propio

Fecha: 2026-12-06. Pedido del autor: actualizar la aplicación "para la base de datos y logueo".

## 1. Base de datos

Dos tablas **nuevas** (las existentes no cambian; `create_all` las añade al arrancar, sin
migrar ni borrar datos):

| Tabla | Contenido |
|---|---|
| `athlete_profiles` | `user_id` (→ `users.id`), `username` (único), `password_hash` (scrypt con sal), sexo, año de nacimiento, peso corporal, categoría, `consent_at`, `updated_at` |
| `auth_tokens` | SHA-256 del token de sesión, `user_id`, creación y vencimiento (30 días) |

Cada deportista es un `User` (nombre visible en `users.display_name`), así que sus sesiones usan
la columna `training_sessions.user_id` que ya existía. Las sesiones anteriores siguen a nombre
de "Usuario local". La base original `data/powerlifting.db` no se tocó; las tablas se crearon en
la base de prueba `pruebas_etapa6.db`.

## 2. Servidor (API)

| Método y ruta | Uso |
|---|---|
| `POST /api/v1/auth/register` | crear cuenta (usuario, contraseña ≥ 6, nombre, consentimiento obligatorio, datos opcionales) → token |
| `POST /api/v1/auth/login` | iniciar sesión → token. 5 intentos fallidos por usuario y dirección: bloqueo de 60 s |
| `POST /api/v1/auth/logout` | anula el token |
| `GET/PUT /api/v1/me` | ver y editar el perfil; cambiar la contraseña exige la actual y anula los tokens anteriores |
| `GET /api/v1/me/sessions[/{id}]` | historial y detalle **solo de las sesiones propias** |

Token en `Authorization: Bearer <token>`. En el WebSocket, el mensaje `start` admite
`auth_token`: la sesión queda a nombre del deportista; un token no válido devuelve el error
`unauthorized`. Sin `auth_token` funciona como antes (usuario local), para no romper clientes
anteriores. Las contraseñas nunca se guardan ni se registran en claro.

Corrección incluida: el cupo de sesiones simultáneas (`max_concurrent_streams`) no se liberaba si
la tarea se cancelaba mientras guardaba la sesión; ahora se libera siempre (era la causa de un
fallo intermitente de `test_stream_end_to_end`).

## 3. App

* Tarjeta **Deportista** en la pantalla inicial: "Inicia sesión" o el nombre de la cuenta.
* **Iniciar sesión / Crear cuenta** (nombre, usuario, contraseña, datos opcionales y
  consentimiento). El teléfono guarda solo el token, no la contraseña.
* **Mi perfil**: editar datos, cambiar contraseña, cerrar sesión.
* "Iniciar análisis" pide iniciar sesión; "Mis sesiones" muestra solo las propias.
* Si el token vence o se anula, la app lo detecta al conectarse y pide entrar de nuevo.

## 4. Panel de escritorio

La pestaña Deportistas muestra usuario, sexo, peso, categoría, año de nacimiento, sesiones y
repeticiones por deportista (nunca la contraseña). Funciona también con bases antiguas sin la
tabla de perfiles.

## 5. Limitaciones y seguridad

* La conexión es HTTP en la red local, sin cifrado TLS: las contraseñas viajan sin cifrar por el
  Wi-Fi. Usar solo en una red de confianza (adecuado para la etapa local; para la nube, HTTPS).
* Los endpoints generales (`/api/v1/sessions`) siguen abiertos si `API_TOKEN` está vacío: el
  panel y las pruebas los usan. La app con sesión iniciada usa solo `/me/...`.
* No hay recuperación de contraseña: si se olvida, hay que crear otra cuenta (o restablecerla
  desde la laptop).
