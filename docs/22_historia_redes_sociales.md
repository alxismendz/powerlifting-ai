# 22. Historia para redes sociales (complemento)

Complemento **fuera del alcance de la tesis**, en la rama
`compartir/historia-progreso` (sale de `registro-pesos/progreso-cargas`).
No cambia el servidor, la base de datos ni el motor de evaluación.

## Qué hace

En **Mi progreso**, el botón **Compartir historia** arma una imagen o un
video vertical (1080 × 1920, formato de historia) con el resumen del
ejercicio elegido y abre el menú Compartir de Android (Instagram, WhatsApp,
Facebook, TikTok, etc.).

La historia muestra solo cifras que ya calcula el informe de progreso
(`/api/v1/progress`); si falta un dato, esa parte no aparece:

- **Técnica**: % de repeticiones sin fallas (primeras vs últimas sesiones, o
  la última sesión si aún no hay suficientes), mini gráfica por sesión y la
  lectura de la tendencia.
- **Peso**: mejor carga, 1RM estimado (Epley, hasta 10 repeticiones) y
  cambio de la carga máxima entre el primer y el último día, con mini gráfica.
- Pie: "Evaluación técnica experimental con visión artificial".

El deportista elige Técnica, Pesos o ambos, y el fondo:

| Fondo | Cómo se arma |
|---|---|
| Sin foto | Imagen PNG dibujada con Flutter. |
| Foto (galería o cámara) | La foto va detrás, recortada a 9:16, con un velo oscuro abajo. PNG. |
| Video (galería o cámara) | Se usan los primeros 15 s. Media3 Transformer lo lleva a 9:16 y pega encima el resumen (PNG transparente). MP4. |

Todo ocurre en el teléfono. Las fotos y videos no se suben al servidor.

## Código

- `mobile/lib/compartir/datos_historia.dart`: qué cifras van en la historia.
- `mobile/lib/compartir/tarjeta_historia.dart`: dibujo de la tarjeta (360 × 640 puntos, exportada ×3).
- `mobile/lib/compartir/pantalla_compartir_historia.dart`: opciones, vista previa y compartir.
- `mobile/android/.../ComponedorVideoHistoria.kt`: video con Media3 (canal `powerlifting_ai/historia`).
- Paquetes nuevos: `share_plus`, `image_picker`; Android: `androidx.media3` 1.10.0
  (transformer, effect, common).

## Pruebas

`mobile/test/historia_test.dart`: cifras tomadas del informe, partes que se
pueden quitar, tarjeta sin desbordes con cada fondo y pantalla. La
composición de video solo se puede probar en el teléfono.
