# 17. Cuentas de deportistas y acceso desde otras redes

Estado: **backend implementado y probado con pruebas automáticas; app y acceso
remoto pendientes.** Decisión del autor (6-dic-2026): acceso remoto con
Tailscale Funnel desde la laptop. El servidor no se publicará en internet
mientras `AUTH_MODE` no sea `users`.

## Modos de autenticación (`AUTH_MODE`)

| Modo | Comportamiento |
|---|---|
| `off` (por defecto) | Igual que antes: sin cuentas, `API_TOKEN` opcional, sesiones a nombre de "Usuario local". |
| `users` | Registro con verificación por correo; el análisis (WebSocket) y las sesiones exigen token del deportista. |

## Datos que se guardan (tablas nuevas, no se modifican las existentes)

- `accounts`: nombre, apellido, correo (verificado), teléfono opcional, hash
  Argon2id de la contraseña, rol (`athlete` / `admin`), versión y fecha del
  consentimiento, consentimiento opcional para uso anónimo en la investigación,
  control de intentos fallidos.
- `competition_profiles`: fecha de nacimiento (la edad se calcula), sexo de
  competencia, estatura, modalidad (raw/equipado), club.
- `bodyweights`: historial de peso corporal con fecha.
- `account_tokens`: SHA-256 de los tokens (acceso 60 min, renovación 30 días,
  de un solo uso).
- `verification_codes`: SHA-256 de códigos de 6 dígitos, 15 min, 5 intentos.

La **categoría de peso y de edad no se guarda ni se calcula todavía**: depende
de la edición del reglamento IPF, que no está confirmada.

Los rangos de validación (edad 10-100, estatura 100-230 cm, peso 30-250 kg)
solo descartan errores de escritura; no son criterios técnicos.

Los nombres `competition_profiles` y `account_tokens` evitan chocar con las
tablas `athlete_profiles` y `auth_tokens` que pudo crear en la base de prueba
una implementación anterior de cuentas, descartada el 6-dic-2026. Esas tablas,
si existen, quedan sin uso y no se borran.

## Endpoints (`/api/v1/auth`)

`GET /consent`, `POST /register`, `POST /verify`, `POST /resend-code`,
`POST /login`, `POST /refresh`, `POST /logout`, `POST /password/forgot`,
`POST /password/reset`, `GET /me`, `PUT /me/profile`, `POST /me/weight`,
`DELETE /me` (derecho de eliminación: borra cuenta, perfil y sesiones).

Administración: `GET /api/v1/admin/athletes` (solo rol `admin`, definido por
`ADMIN_EMAILS`). El WebSocket recibe el token de acceso en `?token=`.

## Seguridad y protección de datos (LOPDP, Ecuador)

- Contraseñas con Argon2id; tokens y códigos guardados solo como hash.
- Bloqueo temporal tras 5 contraseñas incorrectas; respuestas genéricas al
  pedir códigos para no revelar qué correos existen.
- Cada deportista solo ve sus sesiones; el administrador ve todas.
- Consentimiento obligatorio y versionado antes del registro; uso en la
  investigación como autorización aparte.
- Cifrado en tránsito: lo aporta HTTPS de Tailscale Funnel (pendiente).
- Pendiente: copia de respaldo cifrada de la base y texto de consentimiento
  revisado con el tutor.

## Lo que este cambio no hace

El motor de evaluación no usa estatura, peso, sexo ni edad para juzgar la
técnica; no hay umbrales validados que dependan de esos datos. Los datos sirven
para el historial de cada deportista, filtros del administrador y estudios
posteriores.
