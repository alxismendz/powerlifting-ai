/// Analizador del ejercicio de sentadilla (squat).
/// Pendiente de implementación: calcular ángulo de rodilla, ángulo de
/// cadera y profundidad a partir de los keypoints, y aplicar las reglas de
/// `reglas_sentadilla.dart`.
library;

import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';

import '../analizador_base.dart';

class AnalizadorSentadilla implements AnalizadorEjercicio {
  @override
  String get nombre => 'Sentadilla';

  @override
  ResultadoAnalisis analizar(Map<PoseLandmarkType, PoseLandmark> keypoints) {
    // TODO: calcular ángulo de rodilla/cadera (ver procesamiento/angulos.dart)
    // y aplicar reglas_sentadilla.dart.
    return const ResultadoAnalisis(
      mensajes: ['Módulo de sentadilla aún no implementado.'],
    );
  }
}
