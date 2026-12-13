import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powerlifting_ai_movil/compartir/datos_historia.dart';
import 'package:powerlifting_ai_movil/compartir/pantalla_compartir_historia.dart';
import 'package:powerlifting_ai_movil/compartir/tarjeta_historia.dart';
import 'package:powerlifting_ai_movil/modelos/informe_progreso.dart';

void main() {
  // Informe real de core/progreso.py (datos sintéticos) con el bloque de
  // pesos de core/cargas.py.
  final json = jsonDecode(File('test/datos/informe_progreso.json').readAsStringSync()) as Map<String, dynamic>;
  json['cargas'] = jsonDecode(File('test/datos/resumen_cargas.json').readAsStringSync());
  final inf = InformeProgreso.desdeJson(json);

  test('la historia usa solo cifras del informe', () {
    final d = construirDatosHistoria(inf, 'squat');
    final sq = inf.ejercicios['squat']!;
    expect(d.ejercicio, 'Sentadilla');
    expect(d.sesiones, sq.totalSesiones);
    expect(d.tecnica!.antes, sq.sinFallasPrimera);
    expect(d.tecnica!.despues, sq.sinFallasSegunda);
    expect(d.tecnica!.serie.length, sq.validas.length);
    expect(d.tecnica!.tendencia, 'Mejora');
    expect(d.peso!.mejorCarga, 120);
    expect(d.peso!.cambio, 10);
    expect(d.peso!.serie, [110, 105, 112.5, 120]);
  });

  test('cada parte se puede quitar y falta si no hay datos', () {
    expect(construirDatosHistoria(inf, 'squat', tecnica: false).tecnica, isNull);
    expect(construirDatosHistoria(inf, 'squat', pesos: false).peso, isNull);
    expect(construirDatosHistoria(inf, 'squat', tecnica: false, pesos: false).vacia, isTrue);
    final sinPesos = InformeProgreso.desdeJson({...json, 'cargas': null});
    expect(partesDisponibles(sinPesos, 'squat'), (tecnica: true, pesos: false));
    expect(construirDatosHistoria(sinPesos, 'squat').peso, isNull);
  });

  testWidgets('la tarjeta se dibuja con cada fondo sin desbordarse', (tester) async {
    for (final fondo in [TipoFondo.color, TipoFondo.video]) {
      for (final (t, p) in [(true, true), (true, false), (false, true)]) {
        await tester.pumpWidget(MaterialApp(
          home: Center(
            child: TarjetaHistoria(datos: construirDatosHistoria(inf, 'squat', tecnica: t, pesos: p), fondo: fondo),
          ),
        ));
        expect(tester.takeException(), isNull);
      }
    }
  });

  testWidgets('la pantalla muestra la vista previa y el botón', (tester) async {
    await tester.pumpWidget(MaterialApp(home: PantallaCompartirHistoria(informe: inf, ejercicio: 'squat')));
    expect(find.byType(TarjetaHistoria), findsOneWidget);
    expect(find.text('Compartir'), findsOneWidget);
    await tester.tap(find.text('Pesos'));
    await tester.tap(find.text('Técnica'));
    await tester.pump();
    expect(find.text('Elige al menos Técnica o Pesos.'), findsOneWidget);
  });
}
