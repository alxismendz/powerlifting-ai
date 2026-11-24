/// Cálculo de ángulos articulares a partir de tres puntos (geometría
/// vectorial). Equivalente móvil de `procesamiento/angulos.py`.
library;

import 'dart:math' as math;

import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';

/// Calcula el ángulo (en grados, 0-180) formado en el vértice [b], entre
/// los segmentos b->a y b->c.
double calcularAngulo(PoseLandmark a, PoseLandmark b, PoseLandmark c) {
  final v1x = a.x - b.x;
  final v1y = a.y - b.y;
  final v2x = c.x - b.x;
  final v2y = c.y - b.y;

  final normaV1 = math.sqrt(v1x * v1x + v1y * v1y);
  final normaV2 = math.sqrt(v2x * v2x + v2y * v2y);
  if (normaV1 == 0 || normaV2 == 0) return 0.0;

  var coseno = (v1x * v2x + v1y * v2y) / (normaV1 * normaV2);
  coseno = coseno.clamp(-1.0, 1.0);
  return math.acos(coseno) * 180 / math.pi;
}
