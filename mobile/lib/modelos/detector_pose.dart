/// Envoltorio sobre el detector de pose de Google ML Kit.
///
/// Equivalente móvil de `modelos/pose_model.py` en la versión de escritorio.
/// A diferencia de MediaPipe Tasks (usado en escritorio), el modelo de
/// ML Kit Pose Detection viene empaquetado con el paquete de Flutter: no
/// requiere descarga en tiempo de ejecución ni conexión a internet.
library;

import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:camera/camera.dart';
import 'package:flutter/services.dart' show DeviceOrientation;
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';

import '../camara/rotacion.dart';

/// Tiempo máximo que se espera a que ML Kit procese un solo frame. Si se
/// supera (por ejemplo, por sobrecalentamiento del teléfono tras varios
/// minutos de uso continuo), se descarta ese frame en vez de quedar
/// esperando para siempre.
const Duration _tiempoMaximoPorFrame = Duration(seconds: 3);

/// Error de inicialización o de ejecución del detector de pose.
class ErrorDetectorPose implements Exception {
  final String mensaje;
  ErrorDetectorPose(this.mensaje);

  @override
  String toString() => 'ErrorDetectorPose: $mensaje';
}

/// Detector de pose configurado para modo "stream" (video en vivo), acorde
/// a los frames que entrega el paquete `camera`.
class DetectorPose {
  late final PoseDetector _detector;

  DetectorPose({PoseDetectionModel modelo = PoseDetectionModel.base}) {
    final opciones = PoseDetectorOptions(
      mode: PoseDetectionMode.stream,
      model: modelo,
    );
    _detector = PoseDetector(options: opciones);
  }

  /// Procesa un [CameraImage] y devuelve la(s) pose(s) detectada(s) junto con
  /// la [InputImageRotation] usada para interpretar el frame.
  ///
  /// [camara] es la descripción de la cámara activa (se usa para conocer su
  /// orientación de sensor y si es frontal o trasera) y
  /// [orientacionDispositivo] la orientación actual del teléfono, ambas
  /// necesarias para compensar la rotación de la imagen antes de pasarla al
  /// detector, siguiendo el patrón documentado por el paquete
  /// `google_mlkit_pose_detection` para uso con `camera`.
  ///
  /// La rotación se devuelve además de las poses porque
  /// `PoseLandmark.x`/`y` vienen en el sistema de coordenadas crudo del
  /// sensor (el mismo que `imagen.width`/`imagen.height`), no en el de la
  /// vista previa ya rotada; quien dibuja el esqueleto (`PintorEsqueleto`)
  /// necesita esa misma rotación para traducir los puntos correctamente a
  /// píxeles de pantalla.
  Future<(List<Pose> poses, InputImageRotation? rotacion)> procesarFrame(
    CameraImage imagen,
    CameraDescription camara,
    DeviceOrientation orientacionDispositivo,
  ) async {
    final rotacion = _calcularRotacion(camara, orientacionDispositivo);
    if (rotacion == null) return (<Pose>[], null);

    final inputImage = _construirInputImage(imagen, rotacion);
    if (inputImage == null) return (<Pose>[], rotacion);

    try {
      final poses = await _detector.processImage(inputImage).timeout(_tiempoMaximoPorFrame);
      return (poses, rotacion);
    } on TimeoutException {
      // Este es el motivo más probable de que el esqueleto "deje de
      // aparecer" tras un rato de uso: sin este timeout, si un solo frame
      // se quedaba trabado en el detector nativo, este `await` nunca
      // terminaba, `_procesandoFrame` (en pantalla_principal.dart) se
      // quedaba en `true` para siempre y ningún frame futuro volvía a
      // procesarse. Al forzar que este frame se descarte, el siguiente
      // frame de la cámara puede procesarse con normalidad.
      return (<Pose>[], rotacion);
    } catch (e) {
      throw ErrorDetectorPose('Fallo al procesar el frame de la cámara: $e');
    }
  }

  /// Construye el `InputImage` que espera ML Kit a partir de un
  /// `CameraImage` en formato NV21 (Android). Devuelve `null` si el formato
  /// o los metadatos no son válidos, en cuyo caso el frame simplemente se
  /// descarta (es preferible perder un frame a que la app se detenga).
  InputImage? _construirInputImage(CameraImage imagen, InputImageRotation rotacion) {
    if (!Platform.isAndroid) {
      // El proyecto está definido como "solo Android" (ver anteproyecto);
      // esta rama existe únicamente para no romper en tiempo de análisis.
      return null;
    }

    final formato = InputImageFormatValue.fromRawValue(imagen.format.raw);
    if (formato == null || formato != InputImageFormat.nv21) {
      // `camera` en Android debe configurarse con
      // `ImageFormatGroup.nv21` (ver pantalla_principal.dart) para llegar
      // siempre a este punto con el formato correcto.
      return null;
    }

    if (imagen.planes.length != 1) return null;
    final plano = imagen.planes.first;

    return InputImage.fromBytes(
      bytes: plano.bytes,
      metadata: InputImageMetadata(
        size: Size(imagen.width.toDouble(), imagen.height.toDouble()),
        rotation: rotacion,
        format: formato,
        bytesPerRow: plano.bytesPerRow,
      ),
    );
  }

  /// Traduce la orientación del sensor de la cámara y la orientación actual
  /// del dispositivo a la rotación que ML Kit necesita para interpretar
  /// correctamente la imagen. Fórmula estándar para cámaras traseras en
  /// Android (sensorOrientation - deviceOrientation, normalizada a 0-359).
  InputImageRotation? _calcularRotacion(
    CameraDescription camara,
    DeviceOrientation orientacionDispositivo,
  ) {
    final grados = gradosRotacion(camara, orientacionDispositivo);
    return grados == null ? null : InputImageRotationValue.fromRawValue(grados);
  }

  Future<void> cerrar() async {
    await _detector.close();
  }
}
