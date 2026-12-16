// Vistas de cámara (2026-12-16): catálogo de variables por ejercicio y vista.
import 'package:flutter_test/flutter_test.dart';
import 'package:powerlifting_ai_movil/red/protocolo.dart';
import 'package:powerlifting_ai_movil/visualizacion/catalogo_metricas.dart';

void main() {
  test('sin vista se usa la de siempre y el catálogo no cambia', () {
    expect(vistaDe('squat', null), 'lateral');
    expect(vistaDe('bench_press', null), 'frontal');
    expect(metricasDe('squat').first.clave, 'knee_angle');
    expect(metricasDe('squat', 'lateral').first.clave, 'knee_angle');
    expect(metricasDe('bench_press', 'frontal').first.clave, 'elbow_angle');
    expect(nombreConVista('deadlift', 'frontal'), 'Peso muerto · De frente');
  });

  test('vistas nuevas: la primera variable es la señal del contador del servidor', () {
    // Igual que counter.signal en config_frontal.yaml / config_lateral.yaml.
    expect(metricasDe('squat', 'frontal').first.clave, 'hip_height');
    expect(metricasDe('deadlift', 'frontal').first.clave, 'hip_height');
    expect(metricasDe('bench_press', 'lateral').first.clave, 'elbow_angle');
    expect(metricasDe('bench_press', 'lateral').map((m) => m.clave), isNot(contains('elbow_symmetry_index')));
    expect(infoMetrica('squat', 'knee_valgus', 'frontal')?.positivo, 'hacia dentro');
  });

  test('cada regla nueva tiene su característica en el catálogo', () {
    for (final id in [
      'squat_frontal_knee_valgus', 'squat_frontal_knee_width', 'squat_frontal_shoulder_tilt',
      'squat_frontal_hip_tilt', 'squat_frontal_hip_shift', 'squat_frontal_depth',
      'deadlift_frontal_knee_valgus', 'deadlift_frontal_knee_width', 'deadlift_frontal_bar_tilt',
      'deadlift_frontal_shoulder_tilt', 'deadlift_frontal_hip_shift', 'deadlift_frontal_no_downward_movement',
      'bench_lateral_forearm_vertical', 'bench_lateral_bar_path',
    ]) {
      final clave = caracteristicaDeRegla[id];
      expect(clave, isNotNull, reason: id);
      expect(infoCaracteristica(clave!), isNotNull, reason: clave);
    }
  });
}
