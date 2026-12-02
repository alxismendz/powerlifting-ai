// Pruebas de las visualizaciones de retroalimentación técnica. Los valores
// son sintéticos: solo comprueban el dibujo y los estados, no la técnica.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powerlifting_ai_movil/modelos/sesion_registrada.dart';
import 'package:powerlifting_ai_movil/pantallas/pantalla_guia_metricas.dart';
import 'package:powerlifting_ai_movil/pantallas/pantalla_resultados.dart';
import 'package:powerlifting_ai_movil/pantallas/pantalla_sesion_remota.dart';
import 'package:powerlifting_ai_movil/red/protocolo.dart';
import 'package:powerlifting_ai_movil/visualizacion/catalogo_metricas.dart';
import 'package:powerlifting_ai_movil/visualizacion/evaluacion_reglas.dart';
import 'package:powerlifting_ai_movil/visualizacion/graficos.dart';
import 'package:powerlifting_ai_movil/visualizacion/propuesta_mejora.dart';
import 'package:powerlifting_ai_movil/visualizacion/registro_sesion.dart';

Widget _app(Widget hijo) => MaterialApp(theme: ThemeData.dark(), home: hijo);

RegistroSesion _registroSintetico({int n = 120}) {
  final r = RegistroSesion();
  for (var i = 0; i < n; i++) {
    final rodilla = 120 + 50 * math.cos(i / 10);
    r.agregar(
      tsMs: 1000000 + i * 125,
      detectado: i % 30 != 7,
      metricas: {
        'knee_angle': i % 30 == 7 ? null : rodilla,
        'hip_angle': rodilla - 10,
        'trunk_inclination': 30 - (rodilla - 120) / 5,
        'depth_offset': -math.cos(i / 10) * 0.5,
      },
    );
  }
  return r;
}

void main() {
  group('RegistroSesion', () {
    test('guarda huecos como null y calcula rango y cobertura', () {
      final r = RegistroSesion();
      r.agregar(tsMs: 1000, detectado: true, metricas: {'knee_angle': 170});
      r.agregar(tsMs: 1100, detectado: false, metricas: {'knee_angle': null});
      r.agregar(tsMs: 1200, detectado: true, metricas: {'knee_angle': 95});
      r.agregar(tsMs: 1150, detectado: true, metricas: {'knee_angle': 10}); // fuera de orden: se ignora
      expect(r.muestras.length, 3);
      expect(r.serie('knee_angle').map((e) => e.$2), [170, null, 95]);
      expect(r.rango('knee_angle')!.minimo, 95);
      expect(r.rango('knee_angle')!.maximo, 170);
      expect(r.cobertura('knee_angle'), closeTo(2 / 3, 1e-9));
      expect(r.rango('hip_angle'), isNull);
      expect(r.duracionS, closeTo(0.2, 1e-9));
      expect(r.t0S, 1.0);
      expect(r.fotogramasConPersona, 2);
    });

    test('no crece sin límite', () {
      final r = RegistroSesion(capacidad: 100);
      for (var i = 0; i < 1000; i++) {
        r.agregar(tsMs: i, detectado: true, metricas: {'knee_angle': 1});
      }
      expect(r.muestras.length, lessThanOrEqualTo(100));
      expect(r.fotogramas, 1000);
    });
  });

  test('catálogo: toda regla del servidor tiene característica conocida', () {
    for (final f in caracteristicaDeRegla.values) {
      expect(infoCaracteristica(f), isNotNull, reason: f);
    }
    for (final e in ejerciciosDisponibles.keys) {
      expect(metricasDe(e), isNotEmpty, reason: e);
    }
    expect(zonaValidaALaDerecha('>='), isTrue);
    expect(zonaValidaALaDerecha('<='), isFalse);
    expect(zonaValidaALaDerecha(''), isNull);
  });

  test('ReglaEvaluada lee feature, comparator y source', () {
    final r = ReglaEvaluada.desdeJson({
      'rule_id': 'squat_depth', 'status': 'cumple', 'value': 0.12, 'threshold': 0.05,
      'feature': 'max_depth_offset', 'comparator': '>', 'source': 'IPF',
    });
    expect(r.caracteristica, 'max_depth_offset');
    expect(r.comparador, '>');
    expect(r.fuente, 'IPF');
  });

  testWidgets('medidor sin dato muestra guion y no falla', (t) async {
    await t.pumpWidget(_app(Scaffold(
        body: MedidorAngular(info: metricasDe('squat').first, valor: null))));
    expect(find.byType(MedidorAngular), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Ángulo de rodilla: —')), findsOneWidget);
  });

  testWidgets('regla sin umbral: muestra la medida y "Umbral pendiente", sin juicio', (t) async {
    const regla = ReglaEvaluada('squat_depth', 'Profundidad', 'reglamentario', 'no_configurado', 0.21, null,
        'Criterio pendiente de definir y validar',
        caracteristica: 'max_depth_offset', comparador: '>');
    await t.pumpWidget(_app(const Scaffold(body: EscalaRegla(regla: regla))));
    expect(find.text('Umbral pendiente'), findsOneWidget);
    expect(find.textContaining('Medido: 0.21'), findsOneWidget);
    expect(find.textContaining('pendiente de calibración'), findsOneWidget);
    expect(find.text('No cumple'), findsNothing);
  });

  testWidgets('regla con umbral: muestra comparador y umbral', (t) async {
    const regla = ReglaEvaluada('squat_lockout_end', 'Rodillas bloqueadas al final', 'reglamentario', 'no_cumple',
        150, 165, 'Termina con las rodillas completamente extendidas',
        caracteristica: 'knee_angle_end', comparador: '>=');
    await t.pumpWidget(_app(const Scaffold(body: EscalaRegla(regla: regla))));
    expect(find.text('No cumple'), findsOneWidget);
    expect(find.textContaining('umbral >= 165°'), findsOneWidget);
  });

  testWidgets('resultados con conteo desactivado: avisa y no inventa repeticiones', (t) async {
    t.view.physicalSize = const Size(393 * 3, 873 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(_app(PantallaResultados(
      ejercicio: 'squat',
      nombreEjercicio: 'Sentadilla',
      resumen: const {
        'repetitions': 0, 'counter_enabled': false, 'frames_received': 120, 'detection_rate': 0.96,
        'duration_s': 15.0, 'reps': [],
      },
      registro: _registroSintetico(),
    )));
    expect(find.text('conteo sin calibrar'), findsOneWidget);
    expect(find.textContaining('conteo de repeticiones está desactivado'), findsOneWidget);
    expect(find.text('Propuesta para mejorar la técnica'), findsOneWidget);
    expect(find.text('Sin repeticiones completas'), findsOneWidget);
    await t.scrollUntilVisible(find.byType(GraficaSerie), 300);
    await t.scrollUntilVisible(find.text('No se completó ninguna repetición evaluable en esta sesión.'), 300);
    expect(t.takeException(), isNull);
  });

  testWidgets('resultados con repeticiones muestran estados y tempo', (t) async {
    t.view.physicalSize = const Size(393 * 3, 873 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(_app(PantallaResultados(
      ejercicio: 'squat',
      nombreEjercicio: 'Sentadilla',
      resumen: const {
        'repetitions': 1, 'counter_enabled': true, 'frames_received': 120, 'detection_rate': 1.0,
        'duration_s': 15.0,
        'reps': [
          {
            'index': 1, 'start_t': 1001.0, 'turn_t': 1002.2, 'end_t': 1003.0,
            'features': {
              'min_knee_angle': 80.0, 'max_depth_offset': 0.2, 'knee_angle_end': 172.0,
              'time_to_critical_point_s': 1.2, 'time_from_critical_point_s': 0.8, 'duration_s': 2.0,
            },
            'rules': [
              {'rule_id': 'squat_depth', 'description': 'Profundidad', 'kind': 'reglamentario',
               'status': 'no_configurado', 'value': 0.2, 'threshold': null, 'message': '',
               'feature': 'max_depth_offset', 'comparator': '>'},
              {'rule_id': 'squat_lockout_start', 'description': 'Inicio', 'kind': 'reglamentario',
               'status': 'no_evaluable', 'value': null, 'threshold': 170.0, 'message': 'No evaluable'},
            ],
          },
        ],
      },
      registro: _registroSintetico(),
    )));
    await t.scrollUntilVisible(find.text('Repetición 1'), 300);
    expect(find.byType(BarraEstados), findsWidgets);
    expect(find.byType(BarraTempo), findsOneWidget);
    expect(find.text('No evaluable'), findsWidgets);
    expect(t.takeException(), isNull);
  });

  for (final e in ejerciciosDisponibles.keys) {
    testWidgets('panel en vivo de $e cabe en un teléfono', (t) async {
      t.view.physicalSize = const Size(360 * 3, 800 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      final reg = _registroSintetico();
      await t.pumpWidget(_app(Scaffold(
        body: Align(
          alignment: Alignment.bottomCenter,
          child: PanelEnVivo(
            ejercicio: e,
            registro: reg,
            resultado: ResultadoPose(
              seq: 1, detectado: true, puntos: const {}, metricas: reg.muestras.last.valores, fase: 'excentrica',
              estadoRepeticion: 'zona_critica', repeticiones: 2, conteoActivo: true,
              retroalimentacion: const ['No se ven bien: ankle'], tiempoInferenciaMs: 12,
            ),
          ),
        ),
      )));
      expect(t.takeException(), isNull);
      expect(find.byType(MedidorAngular), findsWidgets);
    });

    testWidgets('guía de $e se dibuja sin desbordes', (t) async {
      t.view.physicalSize = const Size(360 * 3, 800 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      await t.pumpWidget(_app(PantallaGuiaMetricas(ejercicioInicial: e)));
      expect(find.byType(DiagramaEjercicio), findsOneWidget);
      await t.scrollUntilVisible(find.text('Alcance y limitaciones'), 300);
      expect(t.takeException(), isNull);
    });
  }

  group('propuesta para mejorar la técnica', () {
    RepeticionRegistrada rep(int i, double prof, double tronco, double subida, {String estado = 'no_configurado'}) =>
        RepeticionRegistrada(i, {
          'max_depth_offset': prof,
          'min_knee_angle': 90,
          'max_trunk_inclination': tronco,
          'time_from_critical_point_s': subida,
        }, [
          ReglaEvaluada('squat_depth', 'Profundidad', 'reglamentario', estado, prof,
              estado == 'no_configurado' ? null : 0.0, estado == 'no_cumple' ? 'Falta profundidad' : '',
              caracteristica: 'max_depth_offset', comparador: '>'),
        ]);

    test('sin umbrales: solo compara repeticiones, no dice "corregir"', () {
      final obs = generarPropuesta(ejercicio: 'squat', repeticiones: [
        rep(1, 0.10, 30, 1.0),
        rep(2, -0.20, 31, 1.1),
        rep(3, 0.12, 29, 1.8),
      ]);
      expect(obs.where((o) => o.tipo == TipoObservacion.corregir), isEmpty);
      final prof = obs.firstWhere((o) => o.caracteristica == 'max_depth_offset');
      expect(prof.resaltar, {2}); // la más alejada de la media
      expect(prof.detalle, contains('R2 bajó menos'));
      expect(obs.firstWhere((o) => o.caracteristica == 'time_from_critical_point_s').resaltar, {3});
      expect(obs.last.tipo, TipoObservacion.pendiente);
    });

    test('con umbral: el "corregir" sale del no_cumple del servidor', () {
      final obs = generarPropuesta(ejercicio: 'squat', repeticiones: [
        rep(1, 0.10, 30, 1.0, estado: 'cumple'),
        rep(2, -0.05, 30, 1.0, estado: 'no_cumple'),
      ]);
      expect(obs.first.tipo, TipoObservacion.corregir);
      expect(obs.first.titulo, 'Falta profundidad');
      expect(obs.first.resaltar, {2});
      expect(obs.where((o) => o.tipo == TipoObservacion.mantener), isEmpty);
    });

    test('toma de video deficiente se informa', () {
      final r = RegistroSesion();
      for (var i = 0; i < 10; i++) {
        r.agregar(tsMs: i * 100, detectado: true, metricas: {'knee_angle': i < 5 ? 120 : null});
      }
      final obs = generarPropuesta(ejercicio: 'squat', repeticiones: const [], registro: r);
      expect(obs.any((o) => o.tipo == TipoObservacion.captura), isTrue);
    });
  });

  testWidgets('umbral de muestreo: el veredicto se marca como tal', (t) async {
    const regla = ReglaEvaluada('squat_lockout_end', 'Rodillas bloqueadas al final', 'reglamentario', 'no_cumple',
        150, 165, 'Termina con las rodillas completamente extendidas',
        caracteristica: 'knee_angle_end', comparador: '>=', estadoUmbral: 'borrador');
    final obs = generarPropuesta(ejercicio: 'squat', repeticiones: [
      const RepeticionRegistrada(1, {'knee_angle_end': 150}, [regla]),
    ]);
    expect(obs.first.tipo, TipoObservacion.corregir);
    expect(obs.first.borrador, isTrue);
    await t.pumpWidget(_app(const Scaffold(body: EscalaRegla(regla: regla))));
    expect(find.text('Umbral de muestreo, sin validar'), findsOneWidget);
  });

  testWidgets('umbral de muestreo: se dibuja y no da veredicto', (t) async {
    final regla = ReglaEvaluada.desdeJson({
      'rule_id': 'squat_lockout_end', 'description': 'Rodillas bloqueadas al final', 'kind': 'reglamentario',
      'status': 'no_configurado', 'value': 168.0, 'threshold': null, 'message': '', 'feature': 'knee_angle_end',
      'comparator': '>=', 'threshold_status': 'pendiente', 'draft_reference': 165.0,
      'draft_reference_note': 'Calibrado con videos públicos; sin validar.',
    });
    expect(regla.referenciaBorrador, 165.0);
    await t.pumpWidget(_app(Scaffold(body: EscalaRegla(regla: regla))));
    expect(find.textContaining('referencia de muestra, sin veredicto'), findsOneWidget);
    expect(find.text('Calibrado con videos públicos; sin validar.'), findsOneWidget);
    expect(find.text('Cumple'), findsNothing);
    expect(find.text('No cumple'), findsNothing);
  });
}
