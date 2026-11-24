# Powerlifting AI — Cliente móvil (Flutter, Android)

El teléfono **captura la cámara y muestra la interfaz**; la laptop procesa
la estimación de pose y el análisis. Basado en el tercer borrador
(`powerlifting_ai_movil_v3`), del que se conservan la cámara frontal y
trasera, la paleta azul/turquesa, el esqueleto alineado y el modo ML Kit.

## Modos de uso

| Modo | Dónde se ejecuta la pose | Para qué |
|---|---|---|
| **Servidor (principal)** | Laptop (MediaPipe / YOLO) | Evaluación técnica, datos, entrenamiento |
| **Local (ML Kit)** | Teléfono | Vista previa sin servidor (código del v3) |

## Ejecutar

```bash
cd mobile
flutter pub get        # instala shared_preferences (nuevo) y actualiza pubspec.lock
flutter analyze        # revisar antes de compilar
flutter test           # pruebas del protocolo
flutter run            # teléfono conectado por USB con depuración activada
```

En la app: **Buscar** (detecta la laptop en la Wi-Fi) o escriba la IP que
muestra el servidor al arrancar → **Probar** → elegir ejercicio →
**Iniciar sesión con el servidor**.

## Estructura

```
lib/
  main.dart                       Tema y pantalla inicial
  config/ajustes_conexion.dart    IP, puerto, token, resolución, calidad, fps
  red/protocolo.dart              Formato de mensajes (igual al backend)
  red/cliente_api.dart            /health y descubrimiento UDP
  red/cliente_stream.dart         WebSocket: control de flujo, reconexión
  camara/conversor_jpeg.dart      NV21 -> JPEG (nativo, MainActivity.kt)
  camara/rotacion.dart            Rotación sensor/dispositivo (compartida)
  pantallas/pantalla_conexion.dart      Conexión y selección de ejercicio
  pantallas/pantalla_sesion_remota.dart Cámara + esqueleto + resultados
  pantallas/pantalla_modo_local.dart    Vista previa ML Kit (sin servidor, sin evaluación)
  pantallas/pantalla_resultados.dart    Resumen (v3, reutilizada)
  procesamiento/esqueleto_remoto.dart   Dibujo del esqueleto del servidor
  procesamiento/, modelos/              Código del v3 para la vista previa local
android/app/src/main/kotlin/.../MainActivity.kt  Canal nativo de conversión JPEG
```

> Etapa 5: `flutter analyze` (0 errores, 0 advertencias) y `flutter test`
> (2 de 2) pasan con Flutter 3.50.1 en Linux. Falta verificar la compilación
> y la instalación en Windows y en el Redmi 13.
