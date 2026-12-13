/// Gráfica del peso anotado en las sesiones (complemento): carga máxima de
/// cada día y 1RM estimado. Va aparte de la gráfica de técnica.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../modelos/registro_cargas.dart';
import '../tema/paleta.dart';

const Color colorCarga = Color(0xFF338CED);
const Color colorRm = acentoInterfaz;

String _dm(DateTime f) => '${f.day.toString().padLeft(2, '0')}/${f.month.toString().padLeft(2, '0')}';

/// Carga máxima (línea continua) y 1RM estimado (discontinua) por día.
class GraficaCargas extends StatelessWidget {
  final List<DiaCargas> dias;
  final double alto;
  const GraficaCargas({super.key, required this.dias, this.alto = 190});

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Gráfica de carga máxima por día',
        child: SizedBox(height: alto, width: double.infinity, child: CustomPaint(painter: _PintorCargas(dias))),
      );
}

class _PintorCargas extends CustomPainter {
  final List<DiaCargas> dias;
  _PintorCargas(this.dias);

  TextPainter _texto(String s) => TextPainter(
        text:
            TextSpan(text: s, style: const TextStyle(fontSize: 10, color: textoSecundario, fontFamily: fuenteGraficos)),
        textDirection: TextDirection.ltr,
      )..layout();

  @override
  void paint(Canvas canvas, Size size) {
    final area = Rect.fromLTRB(40, 6, size.width - 8, size.height - 18);
    canvas.drawRRect(RRect.fromRectAndRadius(area, const Radius.circular(6)), Paint()..color = fondoOscuro);
    if (dias.isEmpty) return;
    final valores = <double>[
      for (final d in dias) d.cargaMax,
      for (final d in dias)
        if (d.rmEstimado != null) d.rmEstimado!
    ];
    var lo = valores.reduce(math.min), hi = valores.reduce(math.max);
    final margen = math.max((hi - lo) * 0.1, 5.0);
    lo = math.max(0, ((lo - margen) / 5).floor() * 5.0);
    hi = ((hi + margen) / 5).ceil() * 5.0;
    final t0 = dias.first.fecha, span = math.max(dias.last.fecha.difference(t0).inDays, 1);
    double px(DateTime f) =>
        dias.length == 1 ? area.center.dx : area.left + 10 + f.difference(t0).inDays / span * (area.width - 20);
    double py(double v) => area.bottom - (v - lo) / (hi - lo) * area.height;

    final rejilla = Paint()
      ..color = superficieElevada
      ..strokeWidth = 1;
    for (var i = 0; i <= 4; i++) {
      final v = lo + (hi - lo) * i / 4;
      final y = py(v);
      canvas.drawLine(Offset(area.left, y), Offset(area.right, y), rejilla);
      final e = _texto(v.toStringAsFixed(0));
      e.paint(canvas, Offset(area.left - e.width - 4, y - e.height / 2));
    }

    void serie(List<Offset> pts, Color color, {bool discontinua = false}) {
      final p = Paint()
        ..color = color
        ..strokeWidth = 2;
      for (var i = 1; i < pts.length; i++) {
        if (!discontinua) {
          canvas.drawLine(pts[i - 1], pts[i], p);
          continue;
        }
        final largo = (pts[i] - pts[i - 1]).distance, pasos = math.max(2, (largo / 6).floor());
        for (var k = 0; k < pasos; k += 2) {
          canvas.drawLine(Offset.lerp(pts[i - 1], pts[i], k / pasos)!,
              Offset.lerp(pts[i - 1], pts[i], math.min(k + 1, pasos) / pasos)!, p);
        }
      }
      for (final o in pts) {
        canvas.drawCircle(o, 4.5, Paint()..color = fondoOscuro);
        canvas.drawCircle(o, 3.5, Paint()..color = color);
      }
    }

    serie([
      for (final d in dias)
        if (d.rmEstimado != null) Offset(px(d.fecha), py(d.rmEstimado!))
    ], colorRm, discontinua: true);
    serie([for (final d in dias) Offset(px(d.fecha), py(d.cargaMax))], colorCarga);

    final e0 = _texto(_dm(dias.first.fecha));
    e0.paint(canvas, Offset(px(dias.first.fecha) - e0.width / 2, area.bottom + 3));
    if (dias.length > 1) {
      final e1 = _texto(_dm(dias.last.fecha));
      e1.paint(canvas, Offset(px(dias.last.fecha) - e1.width / 2, area.bottom + 3));
    }
  }

  @override
  bool shouldRepaint(covariant _PintorCargas o) => o.dias != dias;
}

class LeyendaCarga extends StatelessWidget {
  final Color color;
  final String texto;
  final bool discontinua;
  const LeyendaCarga({super.key, required this.color, required this.texto, this.discontinua = false});

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: discontinua ? 6 : 14, height: 3, color: color),
        if (discontinua) ...[const SizedBox(width: 2), Container(width: 6, height: 3, color: color)],
        const SizedBox(width: 6),
        Text(texto, style: const TextStyle(color: textoSecundario, fontSize: 12)),
      ]);
}
