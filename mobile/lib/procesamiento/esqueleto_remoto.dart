/// Dibujo del esqueleto devuelto por el servidor.
///
/// El servidor entrega coordenadas normalizadas (0-1) respecto a la imagen
/// ya girada a vertical, que tiene la misma relación de aspecto que la
/// vista previa. Por eso basta con escalar al tamaño del lienzo y espejar
/// en la cámara frontal (la vista previa frontal se muestra como espejo).
library;

import 'package:flutter/material.dart';

import '../red/protocolo.dart';
import '../tema/paleta.dart';

class PintorEsqueletoRemoto extends CustomPainter {
  final Map<String, PuntoRemoto> puntos;
  final List<List<String>> conexiones;
  final bool espejar;

  PintorEsqueletoRemoto({required this.puntos, required this.conexiones, required this.espejar});

  Offset _aPixeles(PuntoRemoto p, Size s) =>
      Offset((espejar ? 1 - p.x : p.x) * s.width, p.y * s.height);

  @override
  void paint(Canvas canvas, Size size) {
    final contorno = Paint()
      ..color = Colors.black.withValues(alpha: 0.35)
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round;
    final linea = Paint()
      ..color = azulPrincipal
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    for (final c in conexiones) {
      final a = puntos[c[0]];
      final b = puntos[c[1]];
      if (a == null || b == null) continue;
      final pa = _aPixeles(a, size);
      final pb = _aPixeles(b, size);
      canvas.drawLine(pa, pb, contorno);
      canvas.drawLine(pa, pb, linea);
    }
    for (final p in puntos.values) {
      final centro = _aPixeles(p, size);
      canvas.drawCircle(centro, 8, Paint()..color = Colors.black.withValues(alpha: 0.35));
      // Puntos interpolados (sin detección en este fotograma) en gris.
      canvas.drawCircle(centro, 5.5, Paint()..color = p.interpolado ? Colors.grey : turquesa);
    }
  }

  @override
  bool shouldRepaint(covariant PintorEsqueletoRemoto old) =>
      old.puntos != puntos || old.espejar != espejar || old.conexiones != conexiones;
}
