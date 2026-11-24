/// Analizador del ejercicio de peso muerto (deadlift).
/// Pendiente de implementación.
library;

import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';

import '../analizador_base.dart';

class AnalizadorPesoMuerto implements AnalizadorEjercicio {
  @override
  String get nombre => 'Peso muerto';

  @override
  ResultadoAnalisis analizar(Map<PoseLandmarkType, PoseLandmark> keypoints) {
    // TODO: calcular ángulo de cadera/rodilla en el bloqueo final y la
    // alineación hombro-cadera, y aplicar reglas_peso_muerto.dart.
    return const ResultadoAnalisis(
      mensajes: ['Módulo de peso muerto aún no implementado.'],
    );
  }
}
