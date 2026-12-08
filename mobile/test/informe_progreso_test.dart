import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powerlifting_ai_movil/modelos/informe_progreso.dart';
import 'package:powerlifting_ai_movil/pantallas/pantalla_progreso.dart';

void main() {
  // Respuesta real de core/progreso.py (datos sintéticos: 6 sesiones válidas
  // en 15 días y una sesión corta que no cuenta).
  final json = jsonDecode(File('test/datos/informe_progreso.json').readAsStringSync()) as Map<String, dynamic>;
  final inf = InformeProgreso.desdeJson(json);

  test('lee totales, tendencia y proyección', () {
    final sq = inf.ejercicios['squat']!;
    expect(sq.totalSesiones, 7);
    expect(sq.sesionesValidas, 6);
    expect(sq.validas.length, 6);
    expect(sq.sinFallas.disponible, isTrue);
    expect(sq.sinFallas.interpretacion, 'mejora');
    expect(sq.sinFallas.proyeccion.disponible, isTrue);
    expect(sq.sinFallas.proyeccion.minimo! <= sq.sinFallas.proyeccion.valor!, isTrue);
    expect(sq.mitadesDisponibles, isTrue);
    expect(inf.minSesionesTendencia, 5);
  });

  test('regla de solo referencia no tiene tasa de falla', () {
    final reglas = {for (final r in inf.ejercicios['squat']!.reglas) r.id: r};
    expect(reglas['profundidad']!.soloReferencia, isTrue);
    expect(reglas['profundidad']!.tasaFalla.disponible, isFalse);
    expect(reglas['tronco']!.tasaFalla.interpretacion, 'mejora');
    expect(reglas['tronco']!.fallaPrimera! > reglas['tronco']!.fallaSegunda!, isTrue);
  });

  testWidgets('la gráfica se dibuja con y sin datos', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: GraficaProgreso(ejercicio: inf.ejercicios['squat']!))));
    expect(find.byType(GraficaProgreso), findsOneWidget);
    final vacio = EjercicioProgreso.desdeJson('bench_press',
        <String, dynamic>{'sesiones': [], 'reglas': <String, dynamic>{}, 'totales': <String, dynamic>{}});
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: GraficaProgreso(ejercicio: vacio))));
    expect(tester.takeException(), isNull);
  });
}
