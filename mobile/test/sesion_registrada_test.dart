import 'package:flutter_test/flutter_test.dart';
import 'package:powerlifting_ai_movil/modelos/sesion_registrada.dart';

void main() {
  test('SesionResumida interpreta GET /api/v1/sessions', () {
    final s = SesionResumida.desdeJson({
      'id': 'abc', 'exercise': 'squat', 'started_at': '2026-12-01T14:55:23.863074',
      'frames': 169, 'pose_backend': 'mediapipe', 'repetitions': 0,
    });
    expect(s.fotogramas, 169);
    expect(s.repeticiones, 0);
    // La hora del servidor (UTC) se convierte a la hora local.
    expect(s.inicio!.toUtc(), DateTime.utc(2026, 12, 1, 14, 55, 23, 863, 74));
  });

  test('SesionDetallada interpreta resumen, diagnóstico y reglas', () {
    final d = SesionDetallada.desdeJson({
      'id': 'abc', 'exercise': 'squat', 'frames': 5, 'mean_inference_ms': 13.8,
      'summary': {
        'detection_rate': 0.858, 'counter_enabled': false,
        'diagnostics': {'received_fps': 5.9, 'rotations': {'90': 5}},
      },
      'repetitions': [
        {
          'index': 1,
          'features': {'min_knee_angle': 85.2, 'knee_angle_start': null},
          'rules': [
            {'rule_id': 'squat_depth', 'description': 'Profundidad', 'kind': 'reglamentario',
             'status': 'no_configurado', 'value': 0.1, 'threshold': null, 'message': ''},
          ],
        },
      ],
    });
    expect(d.tasaDeteccion, 0.858);
    expect(d.conteoActivo, isFalse);
    expect(d.diagnostico['received_fps'], 5.9);
    expect(d.repeticiones.single.caracteristicas['knee_angle_start'], isNull);
    expect(d.repeticiones.single.reglas.single.estado, 'no_configurado');
    expect(d.repeticiones.single.reglas.single.umbral, isNull);
  });

  test('Sesión sin resumen (interrumpida) no falla', () {
    final d = SesionDetallada.desdeJson({'id': 'x', 'summary': null, 'repetitions': []});
    expect(d.diagnostico, isEmpty);
    expect(d.tasaDeteccion, isNull);
  });
}
