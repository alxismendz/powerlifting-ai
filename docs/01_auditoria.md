# Etapa 1 — Auditoría de los proyectos anteriores

Archivos revisados (no se modificaron; el nuevo proyecto parte de una copia):

| ZIP | Contenido | Archivos |
|---|---|---|
| `powerlifting_ai_movil_proyecto_base.zip` | Primer cliente Flutter: solo `lib/`, `pubspec.yaml`, README. Sin carpeta `android/`. | 21 |
| `powerlifting_ai_movil_v3.zip` | Tercer borrador: mismo código + correcciones + `android/` ya generado con `flutter create` en la PC del autor + script de instalación. | 51 |

El v3 es un superconjunto del base: difieren solo `main.dart`, `detector_pose.dart`, `pantalla_principal.dart`, `keypoints.dart` y el nuevo `tema/paleta.dart`. **Se toma el v3 como punto de partida.**

## Tecnologías y versiones detectadas (v3)

| Elemento | Versión | Observación |
|---|---|---|
| Flutter / Dart (según `pubspec.lock`) | Flutter ≥ 3.44, Dart ≥ 3.12 | Reciente; compatible con el código actual |
| `camera` | 0.12.1 (CameraX en Android) | Correcto; stream en NV21 |
| `google_mlkit_pose_detection` / `commons` | 0.16.1 / 0.13.0 | Pose en el teléfono (33 puntos BlazePose) |
| Android Gradle Plugin / Kotlin / Gradle | 9.1.0 / 2.4.0 / 9.3.1 | Generados por `flutter create`; Java 17 |
| `gradle.properties` | `-Xmx8G` | Exige 8 GB de RAM para Gradle; bajar a 4G si la laptop se queda corta |
| `android/local.properties` | Rutas de la PC del autor | Específico de la máquina: se excluyó (Flutter lo regenera) |

## Módulos implementados

| Módulo | Estado | Decisión |
|---|---|---|
| Cámara en vivo, frontal/trasera, ciclo de vida | Funcional (probado por el autor) | **Reutilizado** (modo local y modo servidor) |
| Conversión de rotación sensor → pantalla | Funcional | **Reutilizado**, extraído a `camara/rotacion.dart` para compartirlo |
| Dibujo del esqueleto (ML Kit) | Funcional, alineado | **Reutilizado** en modo local; nuevo pintor para coordenadas del servidor |
| Timeout por fotograma (anti-congelamiento) | Funcional | **Reutilizado**; el mismo principio se aplica al streaming (vigilante de 2 s) |
| Paleta y tema | Completo | **Reutilizado** |
| `angulos.dart`, `trayectorias.dart` | Correctos pero sin uso en el flujo | Reutilizados en modo local; el cálculo oficial pasa al backend |
| Analizadores por ejercicio (parámetros/reglas/analizador) | Esqueleto: umbrales `null`, reglas `UnimplementedError` | El **patrón** se conserva y se traslada al backend (`exercises/*/config.yaml` + `analyzer.py`) |
| Pantalla de resultados | Funcional | **Reutilizada** para el resumen de sesión |

## Funcionalidades incompletas y problemas detectados

1. **Arquitectura:** todo el procesamiento ocurre en el teléfono. El nuevo requisito exige procesar en la laptop (modelo, entrenamiento, datos). No existía comunicación de red.
2. **Análisis técnico:** ningún ejercicio calcula variables ni evalúa reglas (placeholders). Correcto no inventar umbrales, pero faltaba el motor que los aplique.
3. **Sin persistencia** de sesiones ni repeticiones; sin posibilidad de construir datasets.
4. **Sin pruebas automatizadas.**
5. **`.gitignore` del v3 ignora implícitamente la scaffolding Android** (comentario): ahora `android/` debe versionarse porque `MainActivity.kt` contiene código propio.
6. **`withOpacity`** está obsoleto en Flutter reciente (solo advertencia); el código nuevo usa `withValues`.
7. **Faltaba el permiso `INTERNET`** en el `AndroidManifest.xml` (imprescindible en compilación *release* para conectarse a la laptop).
8. El README del v3 menciona una "versión de escritorio" con MediaPipe que **no venía en los ZIP**; el backend nuevo cumple ese papel.

## Qué se reutilizó y qué se modificó

- Copiado sin cambios: `tema/`, `procesamiento/`, `ejercicios/` (Dart), `pantalla_resultados.dart`, `android/` (salvo lo indicado).
- Modificado: `main.dart` (pantalla inicial), `pantalla_principal.dart` → `pantalla_modo_local.dart` (solo renombrado), `detector_pose.dart` (usa la rotación compartida), `AndroidManifest.xml` (permisos de red), `MainActivity.kt` (conversión JPEG nativa), `pubspec.yaml` (`shared_preferences`).
- Nuevo: todo `backend/`, comunicación (`red/`), sesión remota, documentación, scripts e infraestructura.
