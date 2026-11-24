/// Extracción, normalización y dibujo de keypoints a partir del resultado
/// de Google ML Kit Pose Detection.
///
/// Este archivo es el equivalente móvil de `procesamiento/keypoints.py` en
/// la versión de escritorio del proyecto: ambos definen el mismo
/// subconjunto de puntos articulares relevantes para powerlifting y la
/// misma lógica de extracción, para que los módulos de cada ejercicio
/// (`ejercicios/`) puedan razonar sobre los mismos nombres sin importar la
/// plataforma.
library;

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';

import '../tema/paleta.dart';

/// Subconjunto de puntos articulares relevantes para el análisis de
/// powerlifting (no se usan los 33 puntos de ML Kit: rostro, dedos, etc.
/// no aportan a estos tres ejercicios).
const List<PoseLandmarkType> puntosRelevantes = [
  PoseLandmarkType.nose,
  PoseLandmarkType.leftShoulder,
  PoseLandmarkType.rightShoulder,
  PoseLandmarkType.leftElbow,
  PoseLandmarkType.rightElbow,
  PoseLandmarkType.leftWrist,
  PoseLandmarkType.rightWrist,
  PoseLandmarkType.leftHip,
  PoseLandmarkType.rightHip,
  PoseLandmarkType.leftKnee,
  PoseLandmarkType.rightKnee,
  PoseLandmarkType.leftAnkle,
  PoseLandmarkType.rightAnkle,
];

/// Conexiones a dibujar entre puntos (solo las relevantes para
/// powerlifting, igual que en la versión de escritorio).
const List<(PoseLandmarkType, PoseLandmarkType)> conexiones = [
  (PoseLandmarkType.leftShoulder, PoseLandmarkType.rightShoulder),
  (PoseLandmarkType.leftShoulder, PoseLandmarkType.leftElbow),
  (PoseLandmarkType.leftElbow, PoseLandmarkType.leftWrist),
  (PoseLandmarkType.rightShoulder, PoseLandmarkType.rightElbow),
  (PoseLandmarkType.rightElbow, PoseLandmarkType.rightWrist),
  (PoseLandmarkType.leftShoulder, PoseLandmarkType.leftHip),
  (PoseLandmarkType.rightShoulder, PoseLandmarkType.rightHip),
  (PoseLandmarkType.leftHip, PoseLandmarkType.rightHip),
  (PoseLandmarkType.leftHip, PoseLandmarkType.leftKnee),
  (PoseLandmarkType.leftKnee, PoseLandmarkType.leftAnkle),
  (PoseLandmarkType.rightHip, PoseLandmarkType.rightKnee),
  (PoseLandmarkType.rightKnee, PoseLandmarkType.rightAnkle),
];

/// Extrae, de una [Pose] detectada por ML Kit, únicamente los puntos
/// definidos en [puntosRelevantes]. Devuelve `null` si falta algún punto
/// (por ejemplo, si la persona no está completamente visible).
Map<PoseLandmarkType, PoseLandmark>? extraerKeypoints(Pose pose) {
  final keypoints = <PoseLandmarkType, PoseLandmark>{};
  for (final tipo in puntosRelevantes) {
    final punto = pose.landmarks[tipo];
    if (punto == null) return null;
    keypoints[tipo] = punto;
  }
  return keypoints;
}

/// `CustomPainter` que dibuja el esqueleto (puntos + conexiones) sobre la
/// vista previa de la cámara.
///
/// Recibe los keypoints ya extraídos, el tamaño real de la imagen analizada
/// (`tamanioImagen`) y la rotación/orientación de cámara usadas para esa
/// imagen (`rotacion`, `direccionCamara`), necesarias para traducir
/// correctamente los puntos al tamaño en el que se está pintando el widget
/// en pantalla.
///
/// `CameraImage.width`/`height` (y por lo tanto las coordenadas `x`/`y` que
/// ML Kit devuelve en cada `PoseLandmark`) están en el sistema de
/// coordenadas crudo del sensor: con el teléfono en modo retrato, el sensor
/// suele entregar los frames "acostados" (p. ej. 1280x720), mientras que
/// `CameraPreview` ya muestra una vista previa rotada y en vertical. Una
/// escala lineal simple (ancho de imagen -> ancho de lienzo) solo es
/// correcta cuando ambos coinciden en orientación, lo cual no ocurre en el
/// caso típico de retrato; de ahí que el esqueleto apareciera desplazado
/// del cuerpo. La cámara frontal añade además un espejado horizontal.
///
/// La lógica de abajo replica la de `coordinates_translator.dart` del
/// ejemplo oficial del paquete `google_ml_kit_flutter` (rama Android, ya
/// que este proyecto es solo Android).
class PintorEsqueleto extends CustomPainter {
  final Map<PoseLandmarkType, PoseLandmark> keypoints;
  final Size tamanioImagen;
  final InputImageRotation rotacion;
  final CameraLensDirection direccionCamara;

  PintorEsqueleto({
    required this.keypoints,
    required this.tamanioImagen,
    required this.rotacion,
    required this.direccionCamara,
  });

  double _traducirX(double x, Size tamanioLienzo) {
    switch (rotacion) {
      case InputImageRotation.rotation90deg:
        // Sin espejar: esta rotación corresponde a la cámara trasera en
        // retrato. Nótese el ancho/alto invertidos: `x` crudo se escala
        // contra la ALTURA de la imagen, porque en esta rotación el eje X
        // del sensor corresponde al eje vertical de la pantalla.
        return x * tamanioLienzo.width / tamanioImagen.height;
      case InputImageRotation.rotation270deg:
        // Corresponde típicamente a la cámara frontal en retrato: además
        // de invertir ancho/alto, se espeja para que el esqueleto coincida
        // con la imagen tal como la ve el usuario.
        return tamanioLienzo.width - (x * tamanioLienzo.width / tamanioImagen.height);
      case InputImageRotation.rotation0deg:
      case InputImageRotation.rotation180deg:
        // El teléfono está en horizontal: aquí sí coinciden los ejes, y el
        // espejado depende únicamente de si la cámara activa es frontal.
        if (direccionCamara == CameraLensDirection.back) {
          return x * tamanioLienzo.width / tamanioImagen.width;
        }
        return tamanioLienzo.width - (x * tamanioLienzo.width / tamanioImagen.width);
    }
  }

  double _traducirY(double y, Size tamanioLienzo) {
    switch (rotacion) {
      case InputImageRotation.rotation90deg:
      case InputImageRotation.rotation270deg:
        return y * tamanioLienzo.height / tamanioImagen.width;
      case InputImageRotation.rotation0deg:
      case InputImageRotation.rotation180deg:
        return y * tamanioLienzo.height / tamanioImagen.height;
    }
  }

  Offset _aPixeles(PoseLandmark punto, Size tamanioLienzo) {
    return Offset(_traducirX(punto.x, tamanioLienzo), _traducirY(punto.y, tamanioLienzo));
  }

  @override
  void paint(Canvas canvas, Size size) {
    // Contorno oscuro debajo de las líneas y los puntos: los hace legibles
    // tanto sobre fondos claros (piel, ropa clara) como oscuros.
    final contornoLineas = Paint()
      ..color = Colors.black.withOpacity(0.35)
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round;
    final pincelLineas = Paint()
      ..color = azulPrincipal
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    final contornoPuntos = Paint()..color = Colors.black.withOpacity(0.35);
    final pincelPuntos = Paint()..color = turquesa;

    for (final (a, b) in conexiones) {
      final puntoA = keypoints[a];
      final puntoB = keypoints[b];
      if (puntoA != null && puntoB != null) {
        final desde = _aPixeles(puntoA, size);
        final hacia = _aPixeles(puntoB, size);
        canvas.drawLine(desde, hacia, contornoLineas);
        canvas.drawLine(desde, hacia, pincelLineas);
      }
    }

    for (final punto in keypoints.values) {
      final centro = _aPixeles(punto, size);
      canvas.drawCircle(centro, 8, contornoPuntos);
      canvas.drawCircle(centro, 5.5, pincelPuntos);
    }
  }

  @override
  bool shouldRepaint(covariant PintorEsqueleto oldDelegate) {
    return oldDelegate.keypoints != keypoints ||
        oldDelegate.tamanioImagen != tamanioImagen ||
        oldDelegate.rotacion != rotacion ||
        oldDelegate.direccionCamara != direccionCamara;
  }
}
