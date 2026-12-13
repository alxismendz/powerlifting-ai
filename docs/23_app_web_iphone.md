# 23. Aplicación web (iPhone y cualquier navegador)

Complemento en la rama `web/app-navegador` (sale de `compartir/historia-progreso`).
Permite usar Powerlifting AI **sin instalar nada**: en un iPhone (Safari), en
un Android sin la APK o en una computadora con cámara.

## Cómo se abre

Con el servidor encendido y publicado en internet (Tailscale Funnel):

    https://alexis.taila3947e.ts.net/

La raíz redirige a `/web/`. En iPhone: Safari → Compartir → **Agregar a
inicio** para tenerla como ícono (pantalla completa, sin barra de Safari).

La cámara del navegador solo funciona con `https://` (o en la misma laptop
con `http://localhost:8000/`). Por la Wi-Fi local con `http://192.168...`
el navegador no deja abrir la cámara.

## Qué incluye

Lo mismo que la app Android, con la misma cuenta y los mismos datos:

- Ingresar, crear cuenta (mismos campos y reglas), verificar el correo con el
  código, recuperar la contraseña, cerrar sesión y eliminar la cuenta.
- Análisis en vivo de sentadilla, press de banca y peso muerto: esqueleto
  sobre la cámara, repeticiones, fase, estados del contador, espera inicial,
  variables y retroalimentación.
- Resultados por repetición: cada criterio con su estado, el valor medido y
  el umbral (o "solo referencia").
- Historial y detalle de cada sesión, con **Peso de la serie** (anotar,
  corregir o quitar).
- Mi progreso: % de repeticiones sin fallas por sesión, comparación de
  mitades, tendencia, fallas por criterio y la gráfica aparte **Peso
  utilizado** (carga máxima del día y 1RM estimado). El administrador puede
  elegir deportista.
- Peso corporal en Mi cuenta.
- **Compartir historia** (Mi progreso → Compartir historia): la misma tarjeta
  9:16 (1080 × 1920) que la app Android, con Técnica y/o Peso, fondo de color
  o foto (galería o cámara). En iPhone abre el menú Compartir (Instagram,
  WhatsApp…); si el navegador no lo permite, "Guardar imagen". Solo usa
  cifras de Mi progreso (`web/historia.js`).

No incluye (por ahora): el fondo de **video** de la historia, el modo sin
conexión y la guía de métricas detallada de la app Android.

## Cómo funciona

- Archivos estáticos en `web/` (HTML, CSS y JavaScript sin compilación ni
  bibliotecas externas). El servidor los sirve en `/web/`
  (`backend/app/api/web.py`) con cabeceras de seguridad (CSP, sin caché
  vieja). `WEB_ENABLED=false` en `.env` los desactiva.
- Usa **los mismos endpoints y el mismo WebSocket** `/ws/v1/stream` que la
  app Android. El motor de evaluación, los umbrales y el contador **no
  cambian**.
- Un navegador no puede poner la cabecera `Authorization` en un WebSocket.
  La app web envía el token como subprotocolo (`powerlifting-ai.v1`,
  `auth.<token>`); así no queda en la dirección ni en los registros. Las
  otras formas (cabecera, `?token=`) siguen igual.
- Los tokens se guardan en el navegador (`localStorage`) y se renuevan
  solos, igual que en Android (acceso 60 min, renovación 30 días).

## Imágenes por segundo (diferencia honesta con Android)

Por internet la app web envía lo mismo que la app Android con datos móviles:
imagen pequeña (lado mayor 320 px), JPEG calidad 50 y hasta 3 imágenes en
vuelo. El límite es 15 imágenes por segundo.

- En la prueba local (Chromium, mismo equipo, motor simulado) llegó a
  ~13 imágenes/s.
- Por internet depende de la red: con datos móviles la app Android midió
  ~2–3 imágenes/s antes del envío en paralelo; la web debería ser parecida,
  **todavía no se midió en un iPhone real**.
- Con pocas imágenes por segundo el contador puede perder repeticiones y el
  criterio "sin movimiento descendente" puede quedar "no evaluable". La
  pantalla en vivo muestra imágenes/s, latencia y perdidas.

## Límites conocidos

- Probado en Chromium (escritorio y vista de iPhone) con cámara simulada y el
  motor `fake`. **Falta probar en Safari de un iPhone real.**
- El servidor acepta 2 sesiones de análisis a la vez
  (`MAX_CONCURRENT_STREAMS`); una tercera recibe "Servidor ocupado".
- La laptop debe estar encendida, con el servidor y Tailscale Funnel activos.
- Safari puede pausar la cámara si se bloquea la pantalla o se cambia de app:
  la página pide mantener la pantalla encendida (Wake Lock, iOS 16.4+).

## Pruebas

`backend/tests/test_app_web.py`: la página se sirve con sus cabeceras, el
WebSocket acepta el subprotocolo con un token válido y lo rechaza con uno
falso o sin token. Backend: 124 pruebas pasan.
