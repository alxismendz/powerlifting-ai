/// Analizador del ejercicio de press de banca (bench press).
/// Pendiente de implementación.
library;

import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';

import '../analizador_base.dart';

class AnalizadorPressBanca implements AnalizadorEjercicio {
  @override
  String get nombre => 'Press de banca';

  @override
  ResultadoAnalisis analizar(Map<PoseLandmarkType, PoseLandmark> keypoints) {
    // TODO: calcular ángulo de codo izquierdo/derecho y su simetría.
    return const ResultadoAnalisis(
      mensajes: ['Módulo de press de banca aún no implementado.'],
    );
  }
}
