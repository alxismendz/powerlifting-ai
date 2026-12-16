// Espera inicial del contador y aviso provisional de vista lateral.
// Valores sintéticos: comprueban el cálculo y el dibujo, no la técnica.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powerlifting_ai_movil/pantallas/pantalla_sesion_remota.dart';
import 'package:powerlifting_ai_movil/red/protocolo.dart';
import 'package:powerlifting_ai_movil/visualizacion/registro_sesion.dart';
import 'package:powerlifting_ai_movil/visualizacion/vista_camara.dart';

Map<String, PuntoRemoto> _torso({required double anchoHombros}) => {
      'left_shoulder': PuntoRemoto(0.5 - anchoHombros / 2, 0.3, 0.9, false),
      'right_shoulder': PuntoRemoto(0.5 + anchoHombros / 2, 0.3, 0.9, false),
      'left_hip': const PuntoRemoto(0.48, 0.6, 0.9, false),
      'right_hip': const PuntoRemoto(0.52, 0.6, 0.9, false),
    };

Widget _panel(String ejercicio, ResultadoPose r, {double espera = 0, MonitorVista? vista, String? elegida}) =>
    MaterialApp(
      theme: ThemeData.dark(),
      home: Scaffold(
        body: Align(
          alignment: Alignment.bottomCenter,
          child: PanelEnVivo(
              ejercicio: ejercicio,
              vistaElegida: elegida,
              resultado: r,
              registro: RegistroSesion(),
              estadoConteo: 'experimental',
              esperaConteoS: espera,
              vista: vista),
        ),
      ),
    );

ResultadoPose _resultado(String estado) => ResultadoPose(
      seq: 1, detectado: true, puntos: const {}, metricas: const {}, fase: 'estable',
      estadoRepeticion: estado, repeticiones: 0, conteoActivo: true,
      retroalimentacion: const [], tiempoInferenciaMs: 10,
    );

void main() {
  test('relación de vista: perfil pequeño, frente grande, sin torso null', () {
    final perfil = relacionVista(_torso(anchoHombros: 0.02), 480, 640)!;
    final frente = relacionVista(_torso(anchoHombros: 0.3), 480, 640)!;
    expect(perfil, lessThan(limiteVistaLateral));
    expect(frente, greaterThan(limiteVistaLateral));
    expect(relacionVista(const {}, 480, 640), isNull);
    expect(relacionVista(_torso(anchoHombros: 0.1), 0, 0), isNull);
  });

  test('monitor de vista usa la mediana de los últimos segundos', () {
    final m = MonitorVista(ventanaS: 3, minimoMuestras: 3);
    m.agregar(0, 0.1);
    expect(m.estado, EstadoVista.sinDatos);
    m.agregar(0.5, 0.9);
    m.agregar(1.0, 0.12);
    expect(m.estado, EstadoVista.lateral); // un valor atípico no cambia la mediana
    for (var t = 5.0; t < 6; t += 0.2) {
      m.agregar(t, 0.8);
    }
    expect(m.estado, EstadoVista.noLateral); // las muestras viejas salen de la ventana
  });

  testWidgets('mientras el contador espera, el panel lo explica', (t) async {
    await t.pumpWidget(_panel('bench_press', _resultado('esperando'), espera: 2));
    expect(find.textContaining('quédate quieto 2 s'), findsOneWidget);
    expect(find.textContaining('brazos extendidos'), findsOneWidget);
    await t.pumpWidget(_panel('deadlift', _resultado('esperando')));
    expect(find.textContaining('agachado en la barra'), findsOneWidget);
    await t.pumpWidget(_panel('squat', _resultado('reposo'), espera: 2));
    expect(find.textContaining('quédate quieto'), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('aviso de vista solo en ejercicios de perfil y con vista no lateral', (t) async {
    final m = MonitorVista(minimoMuestras: 1)..agregar(0, 0.9);
    await t.pumpWidget(_panel('squat', _resultado('reposo'), vista: m));
    expect(find.textContaining('no parece estar de perfil'), findsOneWidget);
    await t.pumpWidget(_panel('bench_press', _resultado('reposo'), vista: m));
    expect(find.textContaining('no parece estar de perfil'), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('vista de frente elegida: avisa si la cámara está de perfil', (t) async {
    final perfil = MonitorVista(minimoMuestras: 1)..agregar(0, 0.15);
    await t.pumpWidget(_panel('squat', _resultado('reposo'), vista: perfil, elegida: 'frontal'));
    expect(find.textContaining('no parece estar de frente'), findsOneWidget);
    final frente = MonitorVista(minimoMuestras: 1)..agregar(0, 0.9);
    await t.pumpWidget(_panel('deadlift', _resultado('reposo'), vista: frente, elegida: 'frontal'));
    expect(find.textContaining('no parece estar'), findsNothing);
    expect(t.takeException(), isNull);
  });
}
