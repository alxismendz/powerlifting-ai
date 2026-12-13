import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powerlifting_ai_movil/modelos/informe_progreso.dart';
import 'package:powerlifting_ai_movil/modelos/registro_cargas.dart';
import 'package:powerlifting_ai_movil/modelos/sesion_registrada.dart';
import 'package:powerlifting_ai_movil/pantallas/formulario_peso_sesion.dart';
import 'package:powerlifting_ai_movil/pantallas/pantalla_historial.dart';
import 'package:powerlifting_ai_movil/pantallas/pantalla_progreso.dart';
import 'package:powerlifting_ai_movil/visualizacion/grafica_cargas.dart';

void main() {
  // Bloque `cargas` real de core/cargas.py (datos sintéticos).
  final json = jsonDecode(File('test/datos/resumen_cargas.json').readAsStringSync()) as Map<String, dynamic>;
  final resumen = ResumenCargas.desdeJson(json);

  test('lee el resumen de pesos por ejercicio', () {
    final sq = resumen.ejercicios['squat']!;
    expect(sq.dias.length, 4);
    expect(sq.sesionesConPeso, 5);
    expect(sq.mejorCarga.kg, 120);
    expect(sq.mejorRm!.kg, closeTo(123.8, 0.05)); // 112,5 × (1 + 3/30)
    expect(sq.cambioCargaMax, 10);
    expect(resumen.ejercicios['deadlift']!.mejorRm, isNull); // 12 repeticiones
    expect(ResumenCargas.desdeJson(null).ejercicios, isEmpty); // servidor sin el complemento
  });

  test('lee el peso de una sesión y arma el cuerpo de envío', () {
    final s = SesionDetallada.desdeJson({
      'id': 'x',
      'exercise': 'squat',
      'frames': 10,
      'summary': {'repetitions': 5},
      'repetitions': [],
      'load': {'weight_kg': 82.5, 'reps': 5, 'reps_corregidas': false, 'rpe': 8, 'notes': null, 'rm_estimado': 96.2},
    });
    expect(s.repeticionesContadas, 5);
    expect(s.carga!.kg, 82.5);
    expect(SesionResumida.desdeJson({'id': 'y', 'load': null}).carga, isNull);
    final inf = InformeProgreso.desdeJson({'ejercicios': <String, dynamic>{}, 'cargas': json});
    expect(inf.cargas.ejercicios.keys, containsAll(['squat', 'deadlift']));
    expect(pesoSesionAJson(kg: 100, notas: ' '), {'weight_kg': 100.0});
    expect(leerNumero('82,5'), 82.5);
  });

  testWidgets('gráfica y sección de peso en Mi progreso', (tester) async {
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(body: SingleChildScrollView(child: SeccionPesoProgreso(cargas: resumen, ejercicio: 'squat')))));
    expect(find.byType(GraficaCargas), findsOneWidget);
    expect(find.text('Peso utilizado'), findsOneWidget);
    await tester
        .pumpWidget(MaterialApp(home: Scaffold(body: SeccionPesoProgreso(cargas: resumen, ejercicio: 'bench_press'))));
    expect(find.byType(GraficaCargas), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tarjeta de peso en el detalle de la sesión', (tester) async {
    var editar = 0;
    await tester.pumpWidget(
        MaterialApp(home: Scaffold(body: TarjetaPesoSesion(carga: null, alEditar: () => editar++, alBorrar: () {}))));
    await tester.tap(find.byKey(const Key('boton_registrar_peso')));
    expect(editar, 1);
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: TarjetaPesoSesion(
                carga: const CargaSesion(kg: 100, repeticiones: 4, repeticionesCorregidas: true),
                alEditar: () {},
                alBorrar: () {}))));
    expect(find.text('Peso: 100 kg'), findsOneWidget);
    expect(find.textContaining('4 rep. (corregidas)'), findsOneWidget);
  });

  testWidgets('el formulario valida y no guarda las reps contadas como corrección', (tester) async {
    Map<String, dynamic>? resultado;
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async {
              resultado = await showModalBottomSheet<Map<String, dynamic>>(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) => const FormularioPesoSesion(repeticionesContadas: 5));
            },
            child: const Text('abrir'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('boton_guardar_peso')));
    await tester.pumpAndSettle();
    expect(find.text('Escribe un peso entre 0 y 600 kg'), findsOneWidget);
    expect(resultado, isNull);

    await tester.enterText(find.byKey(const Key('campo_kg')), '182,5');
    await tester.tap(find.byKey(const Key('boton_guardar_peso')));
    await tester.pumpAndSettle();
    expect(resultado, {'weight_kg': 182.5});

    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('campo_kg')), '180');
    await tester.enterText(find.byKey(const Key('campo_reps')), '4');
    await tester.tap(find.byKey(const Key('boton_guardar_peso')));
    await tester.pumpAndSettle();
    expect(resultado, {'weight_kg': 180.0, 'reps': 4});
  });
}
