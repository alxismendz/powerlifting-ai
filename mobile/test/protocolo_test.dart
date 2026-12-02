import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:powerlifting_ai_movil/red/protocolo.dart';

void main() {
  test('empaquetarFotograma: longitud big-endian + encabezado + JPEG', () {
    final jpeg = Uint8List.fromList([0xFF, 0xD8, 0x01, 0x02]);
    final datos = empaquetarFotograma(seq: 7, ts: 1234, rotacion: 90, jpeg: jpeg);
    final n = ByteData.sublistView(datos, 0, 4).getUint32(0, Endian.big);
    final encabezado = jsonDecode(utf8.decode(datos.sublist(4, 4 + n))) as Map<String, dynamic>;
    expect(encabezado, {'seq': 7, 'ts': 1234, 'rotation': 90});
    expect(datos.sublist(4 + n), jpeg);
  });

  test('empaquetarFotograma incluye los tiempos de diagnóstico opcionales', () {
    final jpeg = Uint8List.fromList([0xFF, 0xD8]);
    final datos = empaquetarFotograma(
        seq: 1, ts: 10, rotacion: 0, jpeg: jpeg, conversionMs: 12.345, latenciaAnteriorMs: 98.76);
    final n = ByteData.sublistView(datos, 0, 4).getUint32(0, Endian.big);
    final encabezado = jsonDecode(utf8.decode(datos.sublist(4, 4 + n))) as Map<String, dynamic>;
    expect(encabezado, {'seq': 1, 'ts': 10, 'rotation': 0, 'conv_ms': 12.3, 'rtt_ms': 98.8});
  });

  test('ResultadoPose.desdeJson interpreta el mensaje del servidor', () {
    final r = ResultadoPose.desdeJson({
      'type': 'pose',
      'seq': 3,
      'detected': true,
      'landmarks': {
        'right_knee': [0.5, 0.6, 0.9, 0],
        'right_hip': [0.4, 0.5, 0.8, 1],
      },
      'metrics': {'knee_angle': 120.5, 'depth_offset': null},
      'phase': 'excentrica',
      'rep_state': 'zona_critica',
      'reps': 2,
      'counter_enabled': true,
      'feedback': ['No se ven bien: ankle'],
      'timing_ms': {'inference': 21.3},
    });
    expect(r.seq, 3);
    expect(r.puntos['right_hip']!.interpolado, isTrue);
    expect(r.metricas['knee_angle'], 120.5);
    expect(r.metricas['depth_offset'], isNull);
    expect(r.repeticiones, 2);
    expect(r.tiempoInferenciaMs, 21.3);
    expect(r.estadoRepeticion, 'zona_critica');
  });
}
