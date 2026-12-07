# 19. Conexión por internet y correo de códigos

Estado (6-dic-2026): código y guías listos; **nada de esto está activado
todavía**. Cada paso marcado con "Autor" requiere una cuenta o una decisión
de ALEXIS.

## 1. Conexión desde datos móviles u otras redes (Tailscale Funnel)

Decisión del autor: Tailscale Funnel desde la laptop. El servidor y la base
de datos siguen en la laptop; Tailscale publica el puerto 8000 en una
dirección HTTPS fija `https://<laptop>.<red>.ts.net` y cifra el tráfico.

1. **Autor:** crear una cuenta gratuita en https://login.tailscale.com/start
   (puede ser con Google).
2. **Autor (o la sesión de la laptop con su autorización escrita):** instalar
   Tailscale en la laptop: `winget install tailscale.tailscale`, abrirlo e
   iniciar sesión con esa cuenta.
3. Ejecutar `scripts\publicar_internet.bat`. La primera vez, Tailscale muestra
   un enlace para permitir Funnel (y los certificados HTTPS) en la red: el
   autor lo abre y acepta. El script se niega a publicar si `.env` no tiene
   `AUTH_MODE=users`.
4. Copiar la dirección `https://….ts.net` que muestra el script y compilar la
   app con ella:
   `flutter build apk --release --dart-define=URL_PUBLICA=https://….ts.net`.
   (También se puede escribir en la app: Ajustes > Avanzado.)
5. Prueba: con el teléfono en datos móviles, la app debe decir "Conectado por
   internet".

Para dejar de publicar: `scripts\detener_internet.bat`. La laptop debe estar
encendida, enchufada y con el servidor abierto para que los deportistas se
conecten.

Notas:
- En la misma Wi-Fi la app sigue usando la red local (más rápida, sin gastar
  datos); solo usa internet si no encuentra la laptop.
- Cada fotograma viaja a la laptop; por datos móviles el análisis consume
  datos y la latencia será mayor que en Wi-Fi (no medido todavía).
- El token de la cuenta viaja en la cabecera `Authorization`, no en la URL,
  para que no quede en los registros del túnel ni del servidor.

## 2. Correo que envía los códigos de verificación (Gmail)

Mientras no se configure, el código aparece solo en el registro del servidor
(sirve para pruebas del autor, no para deportistas).

1. **Autor:** usar (o crear) una cuenta Gmail del sistema, por ejemplo
   `powerliftingai.sistema@gmail.com`.
2. Activar la verificación en dos pasos de esa cuenta y crear una
   "contraseña de aplicación" en https://myaccount.google.com/apppasswords.
3. **Autor, en la laptop:** agregar al `.env` (nunca a Git ni al chat):
   ```
   SMTP_HOST=smtp.gmail.com
   SMTP_PORT=587
   SMTP_USER=correo-del-sistema@gmail.com
   SMTP_PASSWORD=<contraseña de aplicación de 16 letras>
   SMTP_FROM=correo-del-sistema@gmail.com
   ```
4. Reiniciar el servidor y crear una cuenta de prueba: el código debe llegar
   al correo (revisar spam la primera vez).

## 3. iPhone

Decisión del autor (7-dic-2026): **por ahora solo Android**. La base para
iPhone (carpeta `mobile/ios`, conversor BGRA a JPEG, plantilla de
`codemagic.yaml` para TestFlight) quedó guardada en la rama `ios/base-iphone`,
sin compilar ni probar, para retomarla si se decide distribuir en iPhone.
