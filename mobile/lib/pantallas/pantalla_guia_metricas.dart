/// Guía de lectura: qué mide el sistema en cada ejercicio (diagrama con los
/// ángulos), cómo leer cada visualización y cuáles son sus límites.
library;

import 'package:flutter/material.dart';

import '../red/protocolo.dart';
import '../tema/paleta.dart';
import '../visualizacion/catalogo_metricas.dart';
import '../visualizacion/estados_regla.dart';
import '../visualizacion/pintor_angulos.dart';

/// Texto de alcance que se repite en resultados e historial.
const List<String> limitacionesSistema = [
  'Las medidas salen de una sola cámara 2D: un ángulo fuera del plano de la '
      'cámara se ve más pequeño o más grande de lo real. Usa la cámara nivelada. '
      'De perfil no se ve si las rodillas van hacia dentro; de frente no se ve la '
      'flexión de rodilla ni de cadera (por eso cada vista mide cosas distintas).',
  'Las vistas nuevas (sentadilla y peso muerto de frente, press de banca de '
      'perfil) son experimentales: su contador no está calibrado y sus medidas '
      'nuevas todavía no juzgan.',
  'Los puntos son centros articulares estimados por el modelo de pose, no '
      'referencias anatómicas exactas (p. ej. el pliegue de la cadera).',
  'Mientras un umbral no esté calibrado y validado, la regla aparece como '
      '"Umbral pendiente" y el sistema no emite juicio.',
  'El sistema apoya la revisión técnica; no sustituye al juez ni al entrenador '
      'y no realiza diagnóstico médico ni predicción de lesiones.',
];

/// Pose esquemática (no medida) para el diagrama de cada ejercicio.
Map<String, PuntoRemoto> _pose(Map<String, (double, double)> p) =>
    p.map((k, v) => MapEntry(k, PuntoRemoto(v.$1, v.$2, 1, false)));

final Map<String, Map<String, PuntoRemoto>> _posesDiagrama = {
  'squat': _pose({
    'right_shoulder': (0.50, 0.24),
    'right_hip': (0.30, 0.56),
    'right_knee': (0.66, 0.60),
    'right_ankle': (0.52, 0.90),
    'right_wrist': (0.58, 0.26),
    'right_elbow': (0.60, 0.36),
  }),
  'deadlift': _pose({
    'right_shoulder': (0.64, 0.34),
    'right_hip': (0.32, 0.46),
    'right_knee': (0.58, 0.66),
    'right_ankle': (0.48, 0.90),
    'right_elbow': (0.64, 0.52),
    'right_wrist': (0.62, 0.68),
    'right_heel': (0.44, 0.92),
    'right_foot_index': (0.62, 0.92),
  }),
  // Vistas agregadas el 2026-12-16 (clave `ejercicio:vista`).
  'squat:frontal': _pose({
    'right_shoulder': (0.34, 0.22), 'left_shoulder': (0.66, 0.22),
    'right_hip': (0.40, 0.55), 'left_hip': (0.60, 0.55),
    'right_knee': (0.31, 0.70), 'left_knee': (0.62, 0.70),
    'right_ankle': (0.33, 0.90), 'left_ankle': (0.67, 0.90),
  }),
  'deadlift:frontal': _pose({
    'right_shoulder': (0.36, 0.28), 'left_shoulder': (0.64, 0.28),
    'right_elbow': (0.34, 0.44), 'left_elbow': (0.66, 0.44),
    'right_wrist': (0.33, 0.60), 'left_wrist': (0.67, 0.61),
    'right_hip': (0.42, 0.50), 'left_hip': (0.58, 0.50),
    'right_knee': (0.38, 0.70), 'left_knee': (0.60, 0.70),
    'right_ankle': (0.38, 0.90), 'left_ankle': (0.62, 0.90),
  }),
  'bench_press:lateral': _pose({
    'right_shoulder': (0.28, 0.56),
    'right_elbow': (0.36, 0.72),
    'right_wrist': (0.37, 0.40),
    'right_hip': (0.62, 0.58),
    'right_knee': (0.78, 0.46),
    'right_ankle': (0.84, 0.78),
  }),
  'bench_press': _pose({
    'left_shoulder': (0.36, 0.52),
    'left_elbow': (0.16, 0.66),
    'left_wrist': (0.22, 0.30),
    'right_shoulder': (0.64, 0.52),
    'right_elbow': (0.84, 0.66),
    'right_wrist': (0.78, 0.30),
  }),
};

const List<List<String>> _conexionesDiagrama = [
  ['left_shoulder', 'left_hip'],
  ['left_hip', 'left_knee'],
  ['left_knee', 'left_ankle'],
  ['left_hip', 'right_hip'],
  ['right_shoulder', 'right_hip'],
  ['right_hip', 'right_knee'],
  ['right_knee', 'right_ankle'],
  ['right_shoulder', 'right_elbow'],
  ['right_elbow', 'right_wrist'],
  ['right_heel', 'right_foot_index'],
  ['left_shoulder', 'left_elbow'],
  ['left_elbow', 'left_wrist'],
  ['left_shoulder', 'right_shoulder'],
];

class DiagramaEjercicio extends StatelessWidget {
  final String ejercicio;
  final String? vista;
  const DiagramaEjercicio({super.key, required this.ejercicio, this.vista});

  @override
  Widget build(BuildContext context) {
    final clave = claveCatalogo(ejercicio, vista);
    final puntos = _posesDiagrama[clave] ?? _posesDiagrama[ejercicio] ?? const {};
    final etiquetas = {for (final m in metricasDe(ejercicio, vista)) m.clave: m.nombreCorto};
    return AspectRatio(
      aspectRatio: 1,
      child: Container(
        decoration: BoxDecoration(color: fondoOscuro, borderRadius: BorderRadius.circular(14)),
        child: Stack(fit: StackFit.expand, children: [
          CustomPaint(painter: _PintorFigura(puntos, clave)),
          CustomPaint(
            painter: PintorAngulos(
              ejercicio: ejercicio,
              vista: vista,
              puntos: puntos,
              metricas: const {},
              espejar: false,
              etiquetas: etiquetas,
            ),
          ),
          const Positioned(
            right: 8,
            top: 6,
            child:
                Text('Esquema ilustrativo, no es una medida', style: TextStyle(fontSize: 10, color: textoSecundario)),
          ),
        ]),
      ),
    );
  }
}

class _PintorFigura extends CustomPainter {
  final Map<String, PuntoRemoto> puntos;
  final String ejercicio;
  _PintorFigura(this.puntos, this.ejercicio);

  Offset? _p(String n, Size s) {
    final p = puntos[n];
    return p == null ? null : Offset(p.x * s.width, p.y * s.height);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final linea = Paint()
      ..color = azulPrincipal
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round;
    for (final c in _conexionesDiagrama) {
      final a = _p(c[0], size), b = _p(c[1], size);
      if (a != null && b != null) canvas.drawLine(a, b, linea);
    }
    for (final n in puntos.keys) {
      canvas.drawCircle(_p(n, size)!, 5, Paint()..color = turquesa);
    }
    final ref = Paint()
      ..color = textoSecundario
      ..strokeWidth = 1.2;
    void horizontal(String n, String texto) {
      final p = _p(n, size);
      if (p == null) return;
      for (var x = 8.0; x < size.width - 8; x += 10) {
        canvas.drawLine(Offset(x, p.dy), Offset(x + 5, p.dy), ref);
      }
      final t = TextPainter(
          text: TextSpan(text: texto, style: const TextStyle(fontFamily: fuenteGraficos, fontSize: 10, color: textoSecundario)),
          textDirection: TextDirection.ltr)
        ..layout();
      // Leyenda abajo a la izquierda, lejos de las etiquetas de los ángulos.
      final y = size.height - t.height - 8;
      for (var x = 8.0; x < 26; x += 10) {
        canvas.drawLine(Offset(x, y + t.height / 2), Offset(x + 5, y + t.height / 2), ref);
      }
      t.paint(canvas, Offset(30, y));
    }

    switch (ejercicio) {
      case 'squat':
        horizontal('right_knee', 'altura de la rodilla (referencia de profundidad)');
      case 'bench_press':
        horizontal('right_shoulder', 'altura del hombro (referencia del codo)');
      case 'deadlift':
        final w = _p('right_wrist', size);
        if (w != null) {
          for (var y = 8.0; y < size.height - 8; y += 10) {
            canvas.drawLine(Offset(w.dx, y), Offset(w.dx, y + 5), ref);
          }
        }
    }
  }

  @override
  bool shouldRepaint(covariant _PintorFigura o) => o.ejercicio != ejercicio;
}

class PantallaGuiaMetricas extends StatefulWidget {
  final String ejercicioInicial;
  final String? vistaInicial;
  const PantallaGuiaMetricas({super.key, this.ejercicioInicial = 'squat', this.vistaInicial});

  @override
  State<PantallaGuiaMetricas> createState() => _PantallaGuiaMetricasState();
}

class _PantallaGuiaMetricasState extends State<PantallaGuiaMetricas> {
  late String _ejercicio = widget.ejercicioInicial;
  late final Map<String, String> _vistas = {
    ...vistaPredeterminada,
    if (widget.vistaInicial != null) widget.ejercicioInicial: widget.vistaInicial!,
  };
  String get _vista => vistaDe(_ejercicio, _vistas[_ejercicio]);

  @override
  Widget build(BuildContext context) {
    final inferior = MediaQuery.paddingOf(context).bottom;
    return Scaffold(
      appBar: AppBar(title: const Text('Cómo leer el análisis')),
      body: ListView(padding: EdgeInsets.fromLTRB(16, 8, 16, 24 + inferior), children: [
        SegmentedButton<String>(
          segments: [
            for (final e in ejerciciosDisponibles.entries) ButtonSegment(value: e.key, label: Text(e.value)),
          ],
          selected: {_ejercicio},
          showSelectedIcon: false,
          onSelectionChanged: (s) => setState(() => _ejercicio = s.first),
        ),
        const SizedBox(height: 8),
        SegmentedButton<String>(
          segments: [
            for (final v in vistasDisponibles.entries) ButtonSegment(value: v.key, label: Text(v.value)),
          ],
          selected: {_vista},
          showSelectedIcon: false,
          onSelectionChanged: (s) => setState(() => _vistas[_ejercicio] = s.first),
        ),
        const SizedBox(height: 14),
        DiagramaEjercicio(ejercicio: _ejercicio, vista: _vista),
        const SizedBox(height: 16),
        Text('Variables que mide el sistema', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 6),
        for (final m in metricasDe(_ejercicio, _vista))
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${m.nombre}${m.unidad.isEmpty ? '' : ' (${m.unidad})'}',
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text(m.descripcion, style: const TextStyle(color: textoSecundario, fontSize: 13, height: 1.35)),
            ]),
          ),
        const SizedBox(height: 12),
        Text('Cómo leer las gráficas', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 6),
        const _Punto(
            Icons.speed,
            'Medidor',
            'La aguja marca el valor actual. La banda azul clara es el rango '
                'recorrido desde que empezó la sesión (mínimo a máximo).'),
        const _Punto(
            Icons.linear_scale,
            'Escala con signo',
            'La línea central es la referencia geométrica '
                '(misma altura o posición). No es un umbral técnico.'),
        const _Punto(
            Icons.show_chart,
            'Gráfica temporal',
            'Evolución de la variable durante la sesión. Los '
                'cortes son fotogramas en que la articulación no fue visible. Las franjas verdes son repeticiones '
                'detectadas por el servidor.'),
        const _Punto(
            Icons.rule,
            'Escala de cada criterio',
            'El triángulo es la medida de la repetición. Si '
                'el criterio tiene umbral, la línea blanca es el umbral y la zona sombreada es la que cumple.'),
        const SizedBox(height: 12),
        Text('Estados de un criterio', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 6),
        for (final e in estadosRegla) _Punto(e.icono, e.nombre, e.explicacion, color: e.color),
        const SizedBox(height: 12),
        Text('Alcance y limitaciones', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 6),
        for (final l in limitacionesSistema) _Punto(Icons.info_outline, null, l, color: colorAdvertencia),
      ]),
    );
  }
}

class _Punto extends StatelessWidget {
  final IconData icono;
  final String? titulo;
  final String texto;
  final Color color;
  const _Punto(this.icono, this.titulo, this.texto, {this.color = acentoInterfaz});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icono, size: 18, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Text.rich(TextSpan(children: [
              if (titulo != null) TextSpan(text: '$titulo. ', style: const TextStyle(fontWeight: FontWeight.w700)),
              TextSpan(text: texto, style: const TextStyle(color: textoSecundario, height: 1.35)),
            ])),
          ),
        ]),
      );
}
