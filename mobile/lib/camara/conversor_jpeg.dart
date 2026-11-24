/// Conversión de fotogramas de la cámara (YUV/NV21) a JPEG.
///
/// Se hace en código nativo Android (`MainActivity.kt`, `YuvImage`), que es
/// mucho más rápido que convertir píxel a píxel en Dart. Enviar JPEG en
/// lugar de YUV crudo reduce el tráfico Wi-Fi unas 10 veces.
library;

import 'package:camera/camera.dart';
import 'package:flutter/services.dart';

class ConversorJpeg {
  static const MethodChannel _canal = MethodChannel('powerlifting_ai/imagen');

  static Future<Uint8List> convertir(CameraImage imagen, {int calidad = 70}) async {
    final resultado = await _canal.invokeMethod<Uint8List>('aJpeg', {
      'width': imagen.width,
      'height': imagen.height,
      'planes': imagen.planes.map((p) => p.bytes).toList(),
      'rowStrides': imagen.planes.map((p) => p.bytesPerRow).toList(),
      'pixelStrides': imagen.planes.map((p) => p.bytesPerPixel ?? 1).toList(),
      'quality': calidad,
    });
    if (resultado == null) {
      throw PlatformException(code: 'JPEG', message: 'Conversión vacía');
    }
    return resultado;
  }
}
