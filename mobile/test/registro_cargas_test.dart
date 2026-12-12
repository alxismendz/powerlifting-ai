import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powerlifting_ai_movil/modelos/registro_cargas.dart';
import 'package:powerlifting_ai_movil/pantallas/pantalla_cargas.dart';

void main() {
  // Respuesta real de core/cargas.py (datos sintéticos).
  final json = jsonDecode(File('test/datos/resumen_cargas.json').readAsStringSync()) as Map<String, dynamic>;
  final resumen = ResumenCargas.desdeJson(json);

  test('lee el resumen por ejercicio', () {
    final sq = resumen.ejercicios['squat']!;
    expect(sq.dias.length, 4);
    expect(sq.registros, 5);
    expect(sq.mejorCarga.kg, 120);
    expect(sq.mejorRm!.kg, closeTo(123.8, 0.05)); // 112,5 × (1 + 3/30)
    expect(sq.cambioCargaMax, 10);
    expect(resumen.ejercicios['deadlift']!.mejorRm, isNull); // 12 repeticiones
    expect(resumen.maxReps1rm, 10);
  });

  test('lee una anotación y arma el JSON de envío', () {
    final c = CargaRegistrada.desdeJson({
      'id': 3,
      'exercise': 'bench_press',
      'weight_kg': 82.5,
      'sets': 3,
      'reps': 5,
      'rpe': 8,
      'trained_on': '2026-12-10',
      'notes': null,
      'rm_estimado': 96.2,
    });
    expect(c.kg, 82.5);
    expect(c.fecha, DateTime(2026, 12, 10));
    final j =
        cargaAJson(ejercicio: 'squat', kg: 100, series: 3, repeticiones: 5, fecha: DateTime(2026, 1, 5), notas: ' ');
    expect(j, {'exercise': 'squat', 'weight_kg': 100.0, 'sets': 3, 'reps': 5, 'trained_on': '2026-01-05'});
    expect(leerNumero('82,5'), 82.5);
  });

  testWidgets('la gráfica se dibuja sin errores', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: GraficaCargas(dias: resumen.ejercicios['squat']!.dias))));
    expect(find.byType(GraficaCargas), findsOneWidget);
    await tester
        .pumpWidget(MaterialApp(home: Scaffold(body: GraficaCargas(dias: resumen.ejercicios['deadlift']!.dias))));
    expect(tester.takeException(), isNull);
  });

  testWidgets('el formulario valida y devuelve la anotación', (tester) async {
    Map<String, dynamic>? resultado;
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async {
              resultado = await showModalBottomSheet<Map<String, dynamic>>(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) => FormularioCarga(ejercicioInicial: 'deadlift', hoy: DateTime(2026, 12, 12)));
            },
            child: const Text('abrir'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('boton_guardar_carga')));
    await tester.pumpAndSettle();
    expect(find.text('Escribe un peso entre 0 y 600 kg'), findsOneWidget);
    expect(resultado, isNull);

    await tester.enterText(find.byKey(const Key('campo_kg')), '182,5');
    await tester.enterText(find.byKey(const Key('campo_reps')), '3');
    await tester.tap(find.byKey(const Key('boton_guardar_carga')));
    await tester.pumpAndSettle();
    expect(resultado, {
      'exercise': 'deadlift',
      'weight_kg': 182.5,
      'sets': 1,
      'reps': 3,
      'trained_on': '2026-12-12',
    });
  });
}
