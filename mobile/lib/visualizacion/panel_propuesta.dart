/// Tarjetas de la propuesta para mejorar la técnica, con una gráfica de barras
/// que compara cada repetición con la media de la sesión.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../modelos/sesion_registrada.dart';
import '../tema/paleta.dart';
import 'catalogo_metricas.dart';
import 'propuesta_mejora.dart';
import 'registro_sesion.dart';

const Map<TipoObservacion, (IconData, Color, String)> _estilo = {
  TipoObservacion.corregir: (Icons.build_circle, colorError, 'Corregir'),
  TipoObservacion.consistencia: (Icons.compare_arrows, azulPrincipal, 'Consistencia'),
  TipoObservacion.mantener: (Icons.thumb_up_alt, acentoInterfaz, 'Mantener'),
  TipoObservacion.captura: (Icons.videocam, colorAdvertencia, 'Toma de video'),
  TipoObservacion.pendiente: (Icons.hourglass_empty, textoSecundario, 'Pendiente'),
};

class PanelPropuesta extends StatelessWidget {
  final String ejercicio;
  final String? vista;
  final List<RepeticionRegistrada> repeticiones;
  final RegistroSesion? registro;

  const PanelPropuesta({super.key, required this.ejercicio, this.vista, required this.repeticiones, this.registro});

  @override
  Widget build(BuildContext context) {
    final obs = generarPropuesta(ejercicio: ejercicio, vista: vista, repeticiones: repeticiones, registro: registro);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Text('Propuesta para mejorar la técnica', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
      const SizedBox(height: 2),
      const Text(
          'Basada solo en lo que midió el sistema en esta sesión. Sin umbrales calibrados, compara cada '
          'repetición con las demás; no la compara con un valor ideal. La repetición resaltada es la más '
          'distinta, no necesariamente una incorrecta: con una cámara 2D a unos 8 fotogramas por segundo, '
          'diferencias de pocos grados o centésimas pueden ser error de medición.',
          style: TextStyle(fontSize: 12.5, color: textoSecundario, height: 1.35)),
      const SizedBox(height: 10),
      for (final (i, o) in obs.indexed) _TarjetaObservacion(numero: i + 1, obs: o, repeticiones: repeticiones),
    ]);
  }
}

class _TarjetaObservacion extends StatelessWidget {
  final int numero;
  final Observacion obs;
  final List<RepeticionRegistrada> repeticiones;
  const _TarjetaObservacion({required this.numero, required this.obs, required this.repeticiones});

  @override
  Widget build(BuildContext context) {
    final (icono, color, etiqueta) = _estilo[obs.tipo]!;
    final info = obs.caracteristica == null ? null : infoCaracteristica(obs.caracteristica!);
    final valores = <int, double?>{
      if (obs.caracteristica != null)
        for (final r in repeticiones) r.indice: r.caracteristicas[obs.caracteristica!],
    };
    double? umbral;
    double? referencia;
    String? comparador;
    for (final r in repeticiones) {
      for (final g in r.reglas) {
        final car = g.caracteristica.isNotEmpty ? g.caracteristica : caracteristicaDeRegla[g.id];
        if (car == obs.caracteristica && g.umbral == null && g.referenciaBorrador != null) {
          referencia = g.referenciaBorrador;
        }
        if (car == obs.caracteristica && g.umbral != null) {
          umbral = g.umbral;
          comparador = g.comparador;
        }
      }
    }
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border(left: BorderSide(color: color, width: 4)),
        ),
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Icon(icono, color: color, size: 20),
            const SizedBox(width: 8),
            Text('$numero · ${etiqueta.toUpperCase()}',
                style: TextStyle(fontSize: 11, letterSpacing: 0.8, fontWeight: FontWeight.w700, color: color)),
            if (obs.borrador) ...[
              const Spacer(),
              const EtiquetaBorrador(),
            ],
          ]),
          const SizedBox(height: 6),
          Text(obs.titulo, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(obs.detalle, style: const TextStyle(fontSize: 12.5, color: textoSecundario, height: 1.4)),
          if (info != null && valores.values.whereType<double>().length >= 2) ...[
            const SizedBox(height: 10),
            Text('${info.nombre} · línea discontinua = media de la sesión (${info.formatear(_media(valores))})',
                style: const TextStyle(fontSize: 11, color: textoSecundario)),
            const SizedBox(height: 4),
            ComparacionRepeticiones(
                info: info,
                valores: valores,
                resaltar: obs.resaltar,
                umbral: umbral,
                referencia: referencia,
                comparador: comparador),
          ],
        ]),
      ),
    );
  }
}

/// Barras por repetición con la media de la sesión (línea discontinua) y, si
/// la regla tiene umbral, la línea del umbral.
class ComparacionRepeticiones extends StatelessWidget {
  final InfoMetrica info;
  final Map<int, double?> valores;
  final Set<int> resaltar;
  final double? umbral;

  /// Referencia borrador (no evalúa): línea gris.
  final double? referencia;
  final String? comparador;
  final double alto;

  const ComparacionRepeticiones({
    super.key,
    required this.info,
    required this.valores,
    this.resaltar = const {},
    this.umbral,
    this.referencia,
    this.comparador,
    this.alto = 130,
  });

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Comparación de ${info.nombre} entre repeticiones',
        child: SizedBox(
          height: alto,
          width: double.infinity,
          child: CustomPaint(painter: _PintorComparacion(info, valores, resaltar, umbral, referencia)),
        ),
      );
}

class _PintorComparacion extends CustomPainter {
  final InfoMetrica info;
  final Map<int, double?> valores;
  final Set<int> resaltar;
  final double? umbral;
  final double? referencia;
  _PintorComparacion(this.info, this.valores, this.resaltar, this.umbral, this.referencia);

  TextPainter _t(String s, {double tam = 9.5, Color color = textoSecundario, FontWeight peso = FontWeight.w500}) =>
      TextPainter(
        text: TextSpan(
            text: s, style: TextStyle(fontFamily: fuenteGraficos, fontSize: tam, color: color, fontWeight: peso)),
        textDirection: TextDirection.ltr,
      )..layout();

  @override
  void paint(Canvas canvas, Size size) {
    final medidos = valores.values.whereType<double>().toList();
    if (medidos.isEmpty) return;
    // Eje: se amplía alrededor de los datos para que las diferencias se vean,
    // e incluye el 0 en variables con signo y el umbral si existe.
    var yMin = medidos.reduce(math.min), yMax = medidos.reduce(math.max);
    for (final l in [umbral, referencia]) {
      if (l == null) continue;
      yMin = math.min(yMin, l);
      yMax = math.max(yMax, l);
    }
    if (info.tipo == TipoMetrica.bipolar || info.tipo == TipoMetrica.tiempo) {
      yMin = math.min(yMin, 0);
      yMax = math.max(yMax, 0);
    }
    final margen = math.max((yMax - yMin) * 0.25, info.tipo == TipoMetrica.angulo ? 5.0 : 0.05);
    yMin -= margen;
    yMax += margen;
    if (info.tipo == TipoMetrica.tiempo || info.tipo == TipoMetrica.porcentaje) yMin = math.max(yMin, 0);

    const izq = 38.0, abajo = 16.0, arriba = 14.0;
    final area = Rect.fromLTRB(izq, arriba, size.width - 4, size.height - abajo);
    double py(double v) => area.bottom - (v - yMin) / (yMax - yMin) * area.height;

    canvas.drawRRect(RRect.fromRectAndRadius(area, const Radius.circular(6)), Paint()..color = fondoOscuro);
    for (final v in [medidos.reduce(math.min), medidos.reduce(math.max)]) {
      final t = _t(info.formatear(v));
      t.paint(canvas, Offset(area.left - t.width - 4, py(v) - t.height / 2));
    }

    final barras = info.tipo == TipoMetrica.bipolar || info.tipo == TipoMetrica.tiempo;
    final base = barras ? py(0) : area.bottom;
    final n = valores.length;
    final ancho = area.width / n;
    for (final (i, MapEntry(key: rep, value: v)) in valores.entries.indexed) {
      final cx = area.left + ancho * (i + 0.5);
      final etiqueta = _t('R$rep', color: resaltar.contains(rep) ? colorAdvertencia : textoSecundario);
      etiqueta.paint(canvas, Offset(cx - etiqueta.width / 2, area.bottom + 2));
      if (v == null) {
        final t = _t('sin dato');
        t.paint(canvas, Offset(cx - t.width / 2, area.center.dy - t.height / 2));
        continue;
      }
      final y = py(v);
      final color = resaltar.contains(rep) ? colorAdvertencia : azulPrincipal;
      if (barras) {
        // Barras solo cuando el 0 del eje tiene sentido (tiempos, valores con signo).
        final w = math.min(ancho * 0.55, 34.0);
        final r = Rect.fromLTRB(cx - w / 2, math.min(y, base), cx + w / 2, math.max(y, base));
        canvas.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(4)), Paint()..color = color);
      } else {
        // Ángulos: punto sobre un eje ampliado (una barra exageraría la diferencia).
        canvas.drawLine(
            Offset(cx, area.bottom),
            Offset(cx, y),
            Paint()
              ..color = color.withValues(alpha: 0.35)
              ..strokeWidth = 2);
        canvas.drawCircle(Offset(cx, y), 7, Paint()..color = color);
      }
      final t = _t(info.formatear(v), color: textoPrincipal, peso: FontWeight.w700);
      final arribaDe = barras ? math.min(y, base) : y - 8;
      t.paint(canvas, Offset(cx - t.width / 2, math.max(area.top - 12, arribaDe - t.height - 1)));
    }

    // Media de la sesión.
    final media = medidos.reduce((a, b) => a + b) / medidos.length;
    final ym = py(media);
    final p = Paint()
      ..color = textoPrincipal.withValues(alpha: 0.8)
      ..strokeWidth = 1.2;
    for (var x = area.left; x < area.right; x += 8) {
      canvas.drawLine(Offset(x, ym), Offset(math.min(x + 4, area.right), ym), p);
    }

    final u = umbral;
    if (u != null) {
      final yu = py(u);
      canvas.drawLine(
          Offset(area.left, yu),
          Offset(area.right, yu),
          Paint()
            ..color = colorError
            ..strokeWidth = 1.5);
      final tu = _t('umbral ${info.formatear(u)}', color: colorError);
      tu.paint(canvas, Offset(area.left + 2, yu + 1));
    }
    final ref = referencia;
    if (ref != null) {
      final yr = py(ref);
      final gris = Paint()
        ..color = textoSecundario
        ..strokeWidth = 1.5;
      for (var x = area.left; x < area.right; x += 6) {
        canvas.drawLine(Offset(x, yr), Offset(math.min(x + 3, area.right), yr), gris);
      }
      final tr = _t('ref. muestral ${info.formatear(ref)}');
      tr.paint(canvas, Offset(area.left + 2, yr + 1));
    }
  }

  @override
  bool shouldRepaint(covariant _PintorComparacion o) => o.valores != valores || o.umbral != umbral;
}

double? _media(Map<int, double?> valores) {
  final v = valores.values.whereType<double>().toList();
  return v.isEmpty ? null : v.reduce((a, b) => a + b) / v.length;
}

/// Marca de veredicto con umbral borrador (no validado).
class EtiquetaBorrador extends StatelessWidget {
  const EtiquetaBorrador({super.key});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: colorAdvertencia),
        ),
        child: const Text('Umbral sin validar',
            style: TextStyle(fontSize: 10.5, color: colorAdvertencia, fontWeight: FontWeight.w600)),
      );
}
