/// Rotación que hay que aplicar a un fotograma del sensor para que la
/// persona quede de pie. Compartida por el modo local (ML Kit) y el modo
/// servidor (se envía al backend, que gira la imagen antes de inferir).
library;

import 'package:camera/camera.dart';
import 'package:flutter/services.dart' show DeviceOrientation;

/// Grados (0, 90, 180, 270) en sentido horario, o `null` si la orientación
/// del dispositivo no es conocida. Fórmula estándar de Android, la misma del
/// ejemplo oficial de `google_mlkit_flutter`.
int? gradosRotacion(CameraDescription camara, DeviceOrientation orientacion) {
  const giros = {
    DeviceOrientation.portraitUp: 0,
    DeviceOrientation.landscapeLeft: 90,
    DeviceOrientation.portraitDown: 180,
    DeviceOrientation.landscapeRight: 270,
  };
  final giro = giros[orientacion];
  if (giro == null) return null;
  if (camara.lensDirection == CameraLensDirection.front) {
    return (camara.sensorOrientation + giro) % 360;
  }
  return (camara.sensorOrientation - giro + 360) % 360;
}
