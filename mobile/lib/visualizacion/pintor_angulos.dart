/// Ángulos dibujados sobre el esqueleto: arco en la articulación y valor que
/// calculó el servidor. La posición del arco sale de los puntos recibidos; el
/// número es siempre el del servidor (la app no recalcula ángulos).
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../red/protocolo.dart';
import '../tema/paleta.dart';
import 'catalogo_metricas.dart';

/// Lado con mayor confianza media en las articulaciones dadas (aproxima el
/// `SideSelector` del servidor para saber dónde dibujar el arco).
String? ladoVisible(Map<String, PuntoRemoto> puntos, List<String> articulaciones) {
  double puntaje(String lado) {
    var s = 0.0;
    for (final a in articulaciones) {
      s += puntos['${lado}_$a']?.confianza ?? -1;
    }
    return s;
  }

  final i = puntaje('left'), d = puntaje('right');
  if (i < 0 && d < 0) return null;
  return i >= d ? 'left' : 'right';
}

class PintorAngulos extends CustomPainter {
  final String ejercicio;
  final String? vista;
  final Map<String, PuntoRemoto> puntos;
  final Map<String, double?> metricas;
  final bool espejar;

  /// Diagrama explicativo: muestra estos textos en lugar de valores medidos.
  final Map<String, String>? etiquetas;

  PintorAngulos(
      {required this.ejercicio, this.vista, required this.puntos, required this.metricas, required this.espejar, this.etiquetas});

  Offset? _p(String nombre, Size s) {
    final p = puntos[nombre];
    if (p == null) return null;
    return Offset((espejar ? 1 - p.x : p.x) * s.width, p.y * s.height);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final lista = metricasDe(ejercicio, vista);
    // Press de banca de frente: 'elbow_angle' es la media de ambos brazos (sin vértice).
    final mediaDeBrazos = vistaDe(ejercicio, vista) == 'frontal' && ejercicio == 'bench_press';
    final todas = {for (final m in lista) ...m.articulaciones}.toList();
    final lado = ladoVisible(puntos, todas);
    for (final m in lista) {
      final v = metricas[m.clave];
      final texto = etiquetas != null ? etiquetas![m.clave] : (v == null ? null : m.formatear(v));
      if (texto == null || m.articulaciones.isEmpty) continue;
      String nombre(String a) {
        if (m.clave.endsWith('_left')) return 'left_$a';
        if (m.clave.endsWith('_right')) return 'right_$a';
        return '${lado}_$a';
      }

      // En press de banca de frente se dibujan ambos codos; la media no tiene vértice.
      if (m.clave == 'elbow_angle' && mediaDeBrazos) continue;
      if (lado == null && !m.clave.endsWith('_left') && !m.clave.endsWith('_right')) continue;

      if (m.tipo == TipoMetrica.angulo && m.articulaciones.length == 3) {
        final a = _p(nombre(m.articulaciones[0]), size);
        final b = _p(nombre(m.articulaciones[1]), size);
        final c = _p(nombre(m.articulaciones[2]), size);
        if (a == null || b == null || c == null) continue;
        _arco(canvas, b, a, c, texto, size);
      } else if (m.tipo == TipoMetrica.inclinacion && m.articulaciones.length == 2) {
        final inf = _p(nombre(m.articulaciones[0]), size);
        final sup = _p(nombre(m.articulaciones[1]), size);
        if (inf == null || sup == null) continue;
        final largo = (sup - inf).distance * 0.75;
        final vertical = inf - Offset(0, largo);
        _discontinua(canvas, inf, vertical);
        _arco(canvas, inf, vertical, sup, texto, size, radio: 40, color: colorAdvertencia);
      }
    }
  }

  void _arco(Canvas canvas, Offset vertice, Offset a, Offset c, String texto, Size size,
      {double radio = 30, Color color = turquesa}) {
    final aa = math.atan2(a.dy - vertice.dy, a.dx - vertice.dx);
    final ac = math.atan2(c.dy - vertice.dy, c.dx - vertice.dx);
    var barrido = ac - aa;
    while (barrido > math.pi) {
      barrido -= 2 * math.pi;
    }
    while (barrido < -math.pi) {
      barrido += 2 * math.pi;
    }
    final rect = Rect.fromCircle(center: vertice, radius: radio);
    canvas.drawArc(rect, aa, barrido, true, Paint()..color = color.withValues(alpha: 0.22));
    canvas.drawArc(
        rect,
        aa,
        barrido,
        false,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3);
    final medio = aa + barrido / 2;
    // Etiqueta en el lado opuesto al arco para no tapar los segmentos.
    final dir = Offset(math.cos(medio + math.pi), math.sin(medio + math.pi));
    final tp = TextPainter(
      text: TextSpan(
          text: texto,
          style: const TextStyle(
              fontFamily: fuenteGraficos, color: textoPrincipal, fontSize: 13, fontWeight: FontWeight.w800)),
      textDirection: TextDirection.ltr,
    )..layout();
    var centro = vertice + dir * (radio + 14);
    centro = Offset(centro.dx.clamp(tp.width / 2 + 4, size.width - tp.width / 2 - 4),
        centro.dy.clamp(tp.height / 2 + 4, size.height - tp.height / 2 - 4));
    final caja = RRect.fromRectAndRadius(
        Rect.fromCenter(center: centro, width: tp.width + 10, height: tp.height + 4), const Radius.circular(6));
    canvas.drawRRect(caja, Paint()..color = fondoOscuro.withValues(alpha: 0.8));
    canvas.drawRRect(
        caja,
        Paint()
          ..style = PaintingStyle.stroke
          ..color = color
          ..strokeWidth = 1.2);
    tp.paint(canvas, centro - Offset(tp.width / 2, tp.height / 2));
  }

  void _discontinua(Canvas canvas, Offset desde, Offset hasta) {
    final p = Paint()
      ..color = colorAdvertencia.withValues(alpha: 0.8)
      ..strokeWidth = 1.5;
    final total = (hasta - desde).distance;
    if (total == 0) return;
    final u = (hasta - desde) / total;
    for (var d = 0.0; d < total; d += 10) {
      canvas.drawLine(desde + u * d, desde + u * math.min(d + 5, total), p);
    }
  }

  @override
  bool shouldRepaint(covariant PintorAngulos o) => o.puntos != puntos || o.metricas != metricas || o.espejar != espejar;
}
