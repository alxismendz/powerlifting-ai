/// Interfaz común que deben implementar los módulos de análisis de cada
/// ejercicio (sentadilla, press de banca, peso muerto). Equivalente móvil
/// de `ejercicios/base.py` en la versión de escritorio.
library;

import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';

/// Resultado devuelto por un [AnalizadorEjercicio].
class ResultadoAnalisis {
  final Map<String, double> variables;
  final Map<String, String> evaluacion;
  final List<String> mensajes;

  const ResultadoAnalisis({
    this.variables = const {},
    this.evaluacion = const {},
    this.mensajes = const [],
  });
}

abstract class AnalizadorEjercicio {
  String get nombre;

  /// Recibe el mapa de keypoints extraído por
  /// `procesamiento/keypoints.dart` (`extraerKeypoints`) y debe devolver
  /// las variables cinemáticas calculadas, su evaluación técnica y los
  /// mensajes de retroalimentación para el usuario.
  ///
  /// La implementación concreta de cada ejercicio se desarrollará en las
  /// fases del proyecto dedicadas a cada módulo, una vez definidos los
  /// criterios técnicos en sus respectivos archivos de parámetros y reglas.
  ResultadoAnalisis analizar(Map<PoseLandmarkType, PoseLandmark> keypoints);
}
