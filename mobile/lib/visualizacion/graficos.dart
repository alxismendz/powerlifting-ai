/// Elementos gráficos de la retroalimentación técnica: medidor angular,
/// escala bipolar, barra de rango observado, gráfica temporal, barra de
/// estados de reglas y barra de tempo.
///
/// Todos dibujan valores que entrega el servidor. Los ejes salen de
/// `catalogo_metricas.dart` (dominio físico de la medida) y las líneas de
/// umbral solo aparecen si el servidor envía un umbral configurado.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../tema/paleta.dart';
import 'catalogo_metricas.dart';
import 'estados_regla.dart';
import 'registro_sesion.dart';

const Color _pista = Color(0xFF34455E);
const Color _rango = Color(0xFF5B7BA6);

TextPainter _texto(String t, {double tam = 10, Color color = textoSecundario, FontWeight peso = FontWeight.w500}) =>
    TextPainter(
      text: TextSpan(
          text: t, style: TextStyle(fontFamily: fuenteGraficos, fontSize: tam, color: color, fontWeight: peso)),
      textDirection: TextDirection.ltr,
    )..layout();

// ---------------------------------------------------------------------------
// Medidor angular (semicírculo 0-180° o 0-90°)
// ---------------------------------------------------------------------------

/// Medidor semicircular. Para ángulos articulares el semicírculo representa
/// el propio ángulo: la aguja forma con el lado izquierdo el ángulo medido.
/// La banda clara indica el rango recorrido en la sesión (mín.–máx.).
class MedidorAngular extends StatelessWidget {
  final InfoMetrica info;
  final double? valor;
  final RangoObservado? rango;
  final double ancho;

  const MedidorAngular({super.key, required this.info, required this.valor, this.rango, this.ancho = 112});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '${info.nombre}: ${info.formatear(valor)}',
      child: SizedBox(
        width: ancho,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          SizedBox(
            width: ancho,
            height: ancho * 0.52,
            child: CustomPaint(painter: _PintorMedidor(info, valor, rango)),
          ),
          Text(info.formatear(valor),
              maxLines: 1,
              style: TextStyle(
                  fontSize: 17,
                  height: 1.1,
                  fontWeight: FontWeight.w800,
                  color: valor == null ? textoSecundario : textoPrincipal)),
          Text(info.nombreCorto,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11, color: textoSecundario)),
        ]),
      ),
    );
  }
}

class _PintorMedidor extends CustomPainter {
  final InfoMetrica info;
  final double? valor;
  final RangoObservado? rango;
  _PintorMedidor(this.info, this.valor, this.rango);

  @override
  void paint(Canvas canvas, Size size) {
    final grosor = size.width * 0.085;
    final radio = math.min(size.width / 2, size.height) - grosor / 2 - 1;
    final centro = Offset(size.width / 2, size.height - 2);
    final rect = Rect.fromCircle(center: centro, radius: radio);
    double angulo(double v) => math.pi + info.fraccion(v) * math.pi; // izquierda -> derecha

    final pista = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = grosor
      ..strokeCap = StrokeCap.round
      ..color = _pista;
    canvas.drawArc(rect, math.pi, math.pi, false, pista);

    final r = rango;
    if (r != null) {
      final a0 = angulo(r.minimo);
      final a1 = angulo(r.maximo);
      canvas.drawArc(rect, a0, math.max(a1 - a0, 0.02), false, pista..color = _rango);
    }

    // Marcas del eje cada 45° (o cada cuarto del eje).
    final marca = Paint()
      ..color = textoSecundario.withValues(alpha: 0.6)
      ..strokeWidth = 1;
    for (var i = 0; i <= 4; i++) {
      final a = math.pi + i * math.pi / 4;
      final d = Offset(math.cos(a), math.sin(a));
      canvas.drawLine(centro + d * (radio + grosor / 2 + 1), centro + d * (radio + grosor / 2 + 4), marca);
    }

    final v = valor;
    if (v != null) {
      final a = angulo(v);
      final d = Offset(math.cos(a), math.sin(a));
      canvas.drawLine(
          centro,
          centro + d * (radio + grosor / 2),
          Paint()
            ..color = textoPrincipal
            ..strokeWidth = 2.5
            ..strokeCap = StrokeCap.round);
      canvas.drawCircle(centro + d * radio, grosor * 0.55, Paint()..color = acentoInterfaz);
      canvas.drawCircle(centro, 3.5, Paint()..color = textoPrincipal);
    }
  }

  @override
  bool shouldRepaint(covariant _PintorMedidor o) =>
      o.valor != valor || o.rango?.minimo != rango?.minimo || o.rango?.maximo != rango?.maximo;
}

// ---------------------------------------------------------------------------
// Escala bipolar (valor con signo respecto a una referencia geométrica)
// ---------------------------------------------------------------------------

class EscalaBipolar extends StatelessWidget {
  final InfoMetrica info;
  final double? valor;
  final RangoObservado? rango;
  final bool compacta;

  const EscalaBipolar({super.key, required this.info, required this.valor, this.rango, this.compacta = false});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '${info.nombre}: ${info.formatear(valor)}',
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          Expanded(
            child: Text(compacta ? info.nombreCorto : info.nombre,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11, color: textoSecundario)),
          ),
          Text(info.formatear(valor),
              style: TextStyle(
                  fontSize: compacta ? 13 : 14,
                  fontWeight: FontWeight.w700,
                  color: valor == null ? textoSecundario : textoPrincipal)),
        ]),
        const SizedBox(height: 4),
        SizedBox(height: 16, child: CustomPaint(painter: _PintorBipolar(info, valor, rango))),
        const SizedBox(height: 2),
        Row(children: [
          Expanded(
              child: Text(info.negativo ?? '',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 9.5, color: textoSecundario))),
          Expanded(
              child: Text(info.positivo ?? '',
                  textAlign: TextAlign.right,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 9.5, color: textoSecundario))),
        ]),
      ]),
    );
  }
}

class _PintorBipolar extends CustomPainter {
  final InfoMetrica info;
  final double? valor;
  final RangoObservado? rango;
  _PintorBipolar(this.info, this.valor, this.rango);

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;
    final h = size.height * 0.45;
    final fondo = RRect.fromRectAndRadius(Rect.fromLTWH(0, y - h / 2, size.width, h), Radius.circular(h / 2));
    canvas.drawRRect(fondo, Paint()..color = _pista);
    double x(double v) => info.fraccion(v) * size.width;
    final r = rango;
    if (r != null) {
      canvas.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromLTRB(x(r.minimo), y - h / 2, math.max(x(r.maximo), x(r.minimo) + 2), y + h / 2),
              Radius.circular(h / 2)),
          Paint()..color = _rango);
    }
    // Referencia geométrica (0): no es un umbral.
    final x0 = x(0);
    canvas.drawLine(
        Offset(x0, 0),
        Offset(x0, size.height),
        Paint()
          ..color = textoPrincipal.withValues(alpha: 0.7)
          ..strokeWidth = 1.5);
    final v = valor;
    if (v != null) {
      final xv = x(v);
      final fuera = v < info.minimo || v > info.maximo;
      canvas.drawCircle(Offset(xv, y), size.height * 0.42, Paint()..color = fuera ? colorAdvertencia : acentoInterfaz);
      canvas.drawCircle(
          Offset(xv, y),
          size.height * 0.42,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5
            ..color = fondoOscuro);
    }
  }

  @override
  bool shouldRepaint(covariant _PintorBipolar o) =>
      o.valor != valor || o.rango?.minimo != rango?.minimo || o.rango?.maximo != rango?.maximo;
}

// ---------------------------------------------------------------------------
// Barra de rango observado (mín.–máx. de la sesión sobre el eje físico)
// ---------------------------------------------------------------------------

class BarraRango extends StatelessWidget {
  final InfoMetrica info;
  final RangoObservado? rango;
  final double cobertura;

  const BarraRango({super.key, required this.info, required this.rango, required this.cobertura});

  @override
  Widget build(BuildContext context) {
    final r = rango;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(child: Text(info.nombre, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600))),
        Text(r == null ? 'sin datos' : '${info.formatear(r.minimo)} – ${info.formatear(r.maximo)}',
            style: TextStyle(
                fontSize: 13, fontWeight: FontWeight.w700, color: r == null ? textoSecundario : textoPrincipal)),
      ]),
      const SizedBox(height: 6),
      SizedBox(height: 26, child: CustomPaint(painter: _PintorRango(info, r))),
      Text(
        r == null
            ? 'La variable no se pudo medir en ningún fotograma (articulaciones no visibles).'
            : 'Medida en el ${(cobertura * 100).toStringAsFixed(0)} % de los fotogramas'
                '${info.tipo == TipoMetrica.bipolar ? ' · 0 = ${info.negativo == null ? 'referencia' : 'misma altura / posición'}' : ''}',
        style: const TextStyle(fontSize: 11, color: textoSecundario),
      ),
    ]);
  }
}

class _PintorRango extends CustomPainter {
  final InfoMetrica info;
  final RangoObservado? rango;
  _PintorRango(this.info, this.rango);

  @override
  void paint(Canvas canvas, Size size) {
    const alto = 8.0;
    const y = 4.0;
    double x(double v) => info.fraccion(v) * size.width;
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(0, y, size.width, alto), const Radius.circular(4)),
        Paint()..color = _pista);
    // Marcas del eje: extremos y centro.
    for (final v in [info.minimo, (info.minimo + info.maximo) / 2, info.maximo]) {
      final t = _texto(info.formatear(v), tam: 9);
      final xv = x(v).clamp(t.width / 2, size.width - t.width / 2);
      t.paint(canvas, Offset(xv - t.width / 2, y + alto + 3));
    }
    final r = rango;
    if (r == null) return;
    final x0 = x(r.minimo);
    final x1 = math.max(x(r.maximo), x0 + 3);
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTRB(x0, y - 2, x1, y + alto + 2), const Radius.circular(5)),
        Paint()..color = acentoInterfaz);
  }

  @override
  bool shouldRepaint(covariant _PintorRango o) => o.rango != rango;
}

// ---------------------------------------------------------------------------
// Gráfica temporal
// ---------------------------------------------------------------------------

/// Intervalo sombreado en la gráfica (p. ej. una repetición detectada).
class IntervaloGrafica {
  final double desde;
  final double hasta;
  final String etiqueta;
  const IntervaloGrafica(this.desde, this.hasta, this.etiqueta);
}

/// Línea de la variable a lo largo del tiempo. Los `null` cortan la línea.
/// `ventanaS` limita el eje X a los últimos segundos (vista en vivo).
class GraficaSerie extends StatelessWidget {
  final InfoMetrica info;
  final List<(double, double?)> serie;
  final double alto;
  final double? ventanaS;
  final List<IntervaloGrafica> intervalos;
  final bool mostrarEjes;

  const GraficaSerie({
    super.key,
    required this.info,
    required this.serie,
    this.alto = 160,
    this.ventanaS,
    this.intervalos = const [],
    this.mostrarEjes = true,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Gráfica de ${info.nombre} en el tiempo',
      child: SizedBox(
        height: alto,
        width: double.infinity,
        child: CustomPaint(painter: _PintorSerie(info, serie, ventanaS, intervalos, mostrarEjes)),
      ),
    );
  }
}

class _PintorSerie extends CustomPainter {
  final InfoMetrica info;
  final List<(double, double?)> serie;
  final double? ventanaS;
  final List<IntervaloGrafica> intervalos;
  final bool ejes;
  _PintorSerie(this.info, this.serie, this.ventanaS, this.intervalos, this.ejes);

  @override
  void paint(Canvas canvas, Size size) {
    final izq = ejes ? 34.0 : 2.0;
    final abajo = ejes ? 16.0 : 2.0;
    final area = Rect.fromLTRB(izq, 4, size.width - 4, size.height - abajo);

    var yMin = info.minimo, yMax = info.maximo;
    if (yMin.isNaN || yMax.isNaN) {
      final vs = serie.map((e) => e.$2).whereType<double>();
      yMin = vs.isEmpty ? 0 : vs.reduce(math.min);
      yMax = vs.isEmpty ? 1 : vs.reduce(math.max);
      if (yMax - yMin < 1e-6) yMax = yMin + 1;
    }
    final tFin = serie.isEmpty ? 0.0 : serie.last.$1;
    final tIni = ventanaS != null ? tFin - ventanaS! : (serie.isEmpty ? 0.0 : serie.first.$1);
    final dt = math.max(tFin - tIni, 1e-3);
    double px(double t) => area.left + (t - tIni) / dt * area.width;
    double py(double v) => area.bottom - ((v.clamp(yMin, yMax) - yMin) / (yMax - yMin)) * area.height;

    canvas.drawRRect(RRect.fromRectAndRadius(area, const Radius.circular(6)), Paint()..color = fondoOscuro);

    // Repeticiones detectadas por el servidor.
    for (final i in intervalos) {
      if (i.hasta < tIni) continue;
      final r =
          Rect.fromLTRB(math.max(px(i.desde), area.left), area.top, math.min(px(i.hasta), area.right), area.bottom);
      canvas.drawRect(r, Paint()..color = acentoInterfaz.withValues(alpha: 0.12));
      final t = _texto(i.etiqueta, tam: 9, color: acentoInterfaz);
      if (r.width > t.width) t.paint(canvas, Offset(r.left + 3, area.top + 2));
    }

    // Rejilla horizontal: cuartos del eje.
    final rejilla = Paint()
      ..color = _pista
      ..strokeWidth = 1;
    for (var i = 0; i <= 4; i++) {
      final v = yMin + (yMax - yMin) * i / 4;
      final y = py(v);
      canvas.drawLine(Offset(area.left, y), Offset(area.right, y), rejilla);
      if (ejes) {
        final t = _texto(info.formatear(v), tam: 9);
        t.paint(canvas, Offset(area.left - t.width - 4, y - t.height / 2));
      }
    }
    if (info.tipo == TipoMetrica.bipolar && yMin < 0 && yMax > 0) {
      canvas.drawLine(
          Offset(area.left, py(0)),
          Offset(area.right, py(0)),
          Paint()
            ..color = textoSecundario
            ..strokeWidth = 1.2);
    }
    if (ejes) {
      final t0 = _texto('${tIni.toStringAsFixed(0)} s', tam: 9);
      t0.paint(canvas, Offset(area.left, area.bottom + 2));
      final t1 = _texto('${tFin.toStringAsFixed(0)} s', tam: 9);
      t1.paint(canvas, Offset(area.right - t1.width, area.bottom + 2));
    }

    // Línea con cortes donde no hubo dato.
    final linea = Paint()
      ..color = acentoInterfaz
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round;
    final camino = Path();
    var abierto = false;
    (double, double)? ultimo;
    for (final (t, v) in serie) {
      if (t < tIni) continue;
      if (v == null || v.isNaN) {
        abierto = false;
        continue;
      }
      final p = Offset(px(t), py(v));
      if (abierto) {
        camino.lineTo(p.dx, p.dy);
      } else {
        camino.moveTo(p.dx, p.dy);
        abierto = true;
      }
      ultimo = (p.dx, p.dy);
    }
    canvas.save();
    canvas.clipRect(area);
    canvas.drawPath(camino, linea);
    if (ultimo != null) canvas.drawCircle(Offset(ultimo.$1, ultimo.$2), 3.5, Paint()..color = textoPrincipal);
    canvas.restore();

    if (serie.every((e) => e.$2 == null)) {
      final t = _texto('Sin datos de ${info.nombre.toLowerCase()}', tam: 11);
      t.paint(canvas, area.center - Offset(t.width / 2, t.height / 2));
    }
  }

  @override
  bool shouldRepaint(covariant _PintorSerie o) =>
      o.serie.length != serie.length || (serie.isNotEmpty && o.serie.last != serie.last) || o.info != info;
}

// ---------------------------------------------------------------------------
// Distribución de estados de reglas
// ---------------------------------------------------------------------------

/// Barra apilada con cuántas evaluaciones quedaron en cada estado.
class BarraEstados extends StatelessWidget {
  final Map<String, int> conteos;
  const BarraEstados({super.key, required this.conteos});

  @override
  Widget build(BuildContext context) {
    final total = conteos.values.fold<int>(0, (a, b) => a + b);
    if (total == 0) return const SizedBox.shrink();
    final presentes = estadosRegla.where((e) => (conteos[e.id] ?? 0) > 0).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(6),
        child: SizedBox(
          height: 14,
          child: Row(children: [
            for (final e in presentes) Expanded(flex: conteos[e.id]!, child: Container(color: e.color)),
          ]),
        ),
      ),
      const SizedBox(height: 6),
      Wrap(spacing: 12, runSpacing: 4, children: [
        for (final e in presentes)
          Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(e.icono, size: 13, color: e.color),
            const SizedBox(width: 4),
            Text('${e.nombre}: ${conteos[e.id]}', style: const TextStyle(fontSize: 12)),
          ]),
      ]),
    ]);
  }
}

// ---------------------------------------------------------------------------
// Tempo de una repetición
// ---------------------------------------------------------------------------

/// Barra con las dos partes de la repetición: hasta el punto crítico y desde
/// él (para sentadilla y press, descenso y subida; en peso muerto, el
/// contador empieza abajo).
class BarraTempo extends StatelessWidget {
  final double? hasta;
  final double? desde;
  final double escalaS;
  const BarraTempo({super.key, required this.hasta, required this.desde, this.escalaS = 6});

  @override
  Widget build(BuildContext context) {
    final a = hasta, b = desde;
    if (a == null || b == null) return const SizedBox.shrink();
    return LayoutBuilder(builder: (context, c) {
      double w(double s) => (s / escalaS).clamp(0.02, 1.0) * c.maxWidth;
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            width: w(a),
            height: 12,
            decoration: const BoxDecoration(
                color: azulPrincipal, borderRadius: BorderRadius.horizontal(left: Radius.circular(6))),
          ),
          Container(
            width: math.min(w(b), c.maxWidth - w(a)),
            height: 12,
            decoration: const BoxDecoration(
                color: acentoInterfaz, borderRadius: BorderRadius.horizontal(right: Radius.circular(6))),
          ),
        ]),
        const SizedBox(height: 3),
        Text('Hasta el punto crítico ${a.toStringAsFixed(2)} s · desde el punto crítico ${b.toStringAsFixed(2)} s',
            style: const TextStyle(fontSize: 11, color: textoSecundario)),
      ]);
    });
  }
}
