# 21. Actualizar la app Android desde la propia app

Desde la versión 0.3.0 la app revisa, al abrirse, si hay una versión más nueva
publicada en GitHub. Si la hay, muestra **"Actualización disponible"** con el
botón **Actualizar**. No hace falta cable ni PC.

## Qué pasa en el teléfono

1. Al abrir la app se consulta la lista de publicaciones del repositorio
   (`api.github.com/repos/alxismendz/powerlifting-ai/releases`). Se toma la más
   nueva con etiqueta `android-vX.Y.Z` y un archivo `.apk`. Sin internet o si
   GitHub no responde, no se muestra nada.
2. **Actualizar** descarga el APK (unos 60 MB; mejor con Wi-Fi) a la carpeta
   privada de la app.
3. Antes de instalar, la app comprueba:
   - la huella SHA-256 publicada por GitHub, si existe;
   - que el APK sea de esta misma app;
   - que esté firmado con **la misma clave** que la app instalada;
   - que su número de compilación sea mayor.
4. Se abre el instalador de Android. La primera vez Android pide activar
   **"Permitir de esta fuente"** para Powerlifting AI; al volver, la app
   reintenta sola. La persona confirma con **Instalar**. Android no permite
   instalar sin esa confirmación.
5. Los datos de la app (sesión iniciada, ajustes) se conservan.

El botón del teléfono con flecha (arriba a la derecha, "Buscar actualizaciones") hace la
misma revisión a mano y avisa si la app ya está al día.

## Publicar una versión nueva (en la laptop)

1. Subir `version:` en `mobile/pubspec.yaml` (ej. `0.3.0+3` → `0.3.1+4`).
   El número después de `+` debe subir siempre.
2. Ejecutar `scripts\publicar_version_android.bat`. Compila el APK (arm64,
   con la dirección de internet) en `dist\` y, si `gh` está instalado, crea la
   publicación `android-vX.Y.Z`. Si no, abre la página de GitHub para subirlo a
   mano.

## La clave de firma

Android solo acepta una actualización firmada con la misma clave que la app
instalada. Hoy la app se firma con la clave de depuración de la laptop
(`%USERPROFILE%\.android\debug.keystore`), igual que la versión 0.2.0 ya
publicada. Por eso:

- Compilar siempre en la misma laptop.
- Guardar una copia de `debug.keystore` fuera de la laptop. Si se pierde, cada
  teléfono tendría que desinstalar e instalar de nuevo una vez.
- No sirve para Play Store; para eso haría falta una clave de publicación
  propia, y el cambio también exigiría reinstalar una vez.

## Limitaciones

- La versión 0.2.0 no tiene esta función: el paso a 0.3.0 se hace una sola vez
  abriendo en el teléfono el enlace de la publicación de GitHub, descargando el
  APK e instalando encima (sin cable). Desde 0.3.0 en adelante, el aviso aparece
  solo.
- La API pública de GitHub permite 60 consultas por hora por conexión; la app
  consulta una vez al abrirse.
- Probado con pruebas automáticas (versión y elección de la publicación). El
  flujo completo en el teléfono (descarga, permiso, instalador) queda por
  probar en el Redmi 13.
