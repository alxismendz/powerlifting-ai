/// Tarjeta vertical (9:16) que se comparte como historia. Se dibuja a
/// 360 × 640 puntos y se exporta a 1080 × 1920 píxeles.
library;

import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../pantallas/formulario_peso_sesion.dart' show textoKg;
import '../tema/paleta.dart';
import 'datos_historia.dart';

const double anchoHistoria = 360;
const double altoHistoria = 640;

/// Píxeles de la imagen exportada (1080 × 1920).
const double escalaExportacion = 3;

enum TipoFondo { color, foto, video }

String _pct(double v) => '${(v * 100).toStringAsFixed(0)} %';
String _dm(DateTime f) => '${f.day.toString().padLeft(2, '0')}/${f.month.toString().padLeft(2, '0')}';

class TarjetaHistoria extends StatelessWidget {
  final DatosHistoria datos;
  final TipoFondo fondo;

  /// Foto de fondo (solo con [TipoFondo.foto]).
  final File? foto;

  const TarjetaHistoria({super.key, required this.datos, this.fondo = TipoFondo.color, this.foto});

  @override
  Widget build(BuildContext context) {
    final conImagen = fondo != TipoFondo.color;
    return SizedBox(
      width: anchoHistoria,
      height: altoHistoria,
      child: DefaultTextStyle(
        style: const TextStyle(color: textoPrincipal, fontFamily: fuenteGraficos, fontSize: 12),
        child: Stack(fit: StackFit.expand, children: [
          if (fondo == TipoFondo.color)
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [superficieElevada, fondoOscuro],
                ),
              ),
            ),
          if (fondo == TipoFondo.foto && foto != null) Image.file(foto!, fit: BoxFit.cover),
          if (conImagen)
            // Velo oscuro abajo para que el texto se lea sobre cualquier imagen.
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: [0, 0.35, 1],
                  colors: [Color(0x00000000), Color(0x33000000), Color(0xD9000000)],
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 26, 22, 18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const _Marca(),
              if (conImagen) const Spacer() else const Spacer(flex: 1),
              Text(datos.ejercicio,
                  style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800, height: 1.1)),
              const SizedBox(height: 4),
              Text(_periodo(), style: const TextStyle(color: textoSecundario, fontSize: 12)),
              const SizedBox(height: 14),
              if (datos.tecnica != null) _BloqueTecnica(datos.tecnica!),
              if (datos.tecnica != null && datos.peso != null) const SizedBox(height: 12),
              if (datos.peso != null) _BloquePeso(datos.peso!),
              if (!conImagen) const Spacer(flex: 2) else const SizedBox(height: 14),
              const Text('Evaluación técnica experimental con visión artificial',
                  style: TextStyle(color: textoSecundario, fontSize: 9.5)),
            ]),
          ),
        ]),
      ),
    );
  }

  String _periodo() {
    final s = '${datos.sesiones} ${datos.sesiones == 1 ? 'sesión' : 'sesiones'}';
    final d = datos.desde, h = datos.hasta;
    if (d == null || h == null) return s;
    if (d.year == h.year && d.month == h.month && d.day == h.day) return '$s · ${_dm(d)}/${d.year}';
    return '$s · ${_dm(d)} – ${_dm(h)}/${h.year}';
  }
}

class _Marca extends StatelessWidget {
  const _Marca();

  @override
  Widget build(BuildContext context) => Row(children: [
        Container(
          width: 22,
          height: 22,
          decoration: BoxDecoration(color: acentoInterfaz, borderRadius: BorderRadius.circular(6)),
          child: const Icon(Icons.fitness_center, size: 14, color: fondoOscuro),
        ),
        const SizedBox(width: 8),
        const Text('POWERLIFTING AI',
            style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: 1.6, fontSize: 12)),
      ]);
}

class _Panel extends StatelessWidget {
  final String titulo;
  final List<Widget> hijos;
  const _Panel(this.titulo, this.hijos);

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
        decoration: BoxDecoration(
          color: const Color(0xB3101827),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0x3313B8A6)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(titulo.toUpperCase(),
              style: const TextStyle(color: acentoInterfaz, fontWeight: FontWeight.w700, letterSpacing: 1.2, fontSize: 10)),
          const SizedBox(height: 6),
          ...hijos,
        ]),
      );
}

class _BloqueTecnica extends StatelessWidget {
  final TecnicaHistoria t;
  const _BloqueTecnica(this.t);

  @override
  Widget build(BuildContext context) {
    const grande = TextStyle(fontSize: 34, fontWeight: FontWeight.w800, height: 1.05);
    return _Panel('Técnica', [
      if (t.comparaMitades)
        Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(_pct(t.antes!), style: grande.copyWith(color: textoSecundario, fontSize: 24)),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Icon(Icons.arrow_forward, size: 20, color: textoSecundario),
          ),
          Text(_pct(t.despues!), style: grande.copyWith(color: t.despues! >= t.antes! ? acentoInterfaz : textoPrincipal)),
        ])
      else
        Text(_pct(t.ultima), style: grande),
      const SizedBox(height: 2),
      Text(
        t.comparaMitades
            ? 'repeticiones sin fallas · primeras ${t.sesionesPorMitad} vs últimas ${t.sesionesPorMitad} sesiones'
            : 'repeticiones sin fallas en la última sesión',
        style: const TextStyle(color: textoSecundario, fontSize: 10.5),
      ),
      if (t.serie.length > 1) ...[
        const SizedBox(height: 8),
        MiniGrafica(valores: t.serie, minimo: 0, maximo: 1),
      ],
      if (t.tendencia != null) ...[
        const SizedBox(height: 6),
        Text('Tendencia: ${t.tendencia}',
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: t.mejora ? acentoInterfaz : textoSecundario)),
      ],
    ]);
  }
}

class _BloquePeso extends StatelessWidget {
  final PesoHistoria p;
  const _BloquePeso(this.p);

  @override
  Widget build(BuildContext context) {
    final cambio = p.cambio;
    return _Panel('Peso', [
      Row(children: [
        Expanded(child: _Dato('Mejor carga', textoKg(p.mejorCarga))),
        if (p.mejorRm != null) Expanded(child: _Dato('1RM estimado', textoKg(p.mejorRm!))),
        if (cambio != null)
          Expanded(
            child: _Dato('Desde ${_dm(p.primerDia)}', '${cambio >= 0 ? '+' : '−'}${textoKg(cambio.abs())}',
                color: cambio > 0 ? acentoInterfaz : null),
          ),
      ]),
      if (p.serie.length > 1) ...[
        const SizedBox(height: 8),
        MiniGrafica(valores: p.serie),
      ],
    ]);
  }
}

class _Dato extends StatelessWidget {
  final String clave;
  final String valor;
  final Color? color;
  const _Dato(this.clave, this.valor, {this.color});

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(valor, style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: color)),
        Text(clave, style: const TextStyle(color: textoSecundario, fontSize: 10)),
      ]);
}

/// Línea simple de los valores en orden (sin ejes), para la historia.
class MiniGrafica extends StatelessWidget {
  final List<double> valores;
  final double? minimo;
  final double? maximo;
  const MiniGrafica({super.key, required this.valores, this.minimo, this.maximo});

  @override
  Widget build(BuildContext context) =>
      SizedBox(height: 42, width: double.infinity, child: CustomPaint(painter: _PintorMini(valores, minimo, maximo)));
}

class _PintorMini extends CustomPainter {
  final List<double> v;
  final double? minimo;
  final double? maximo;
  _PintorMini(this.v, this.minimo, this.maximo);

  @override
  void paint(Canvas canvas, Size size) {
    if (v.length < 2) return;
    var lo = minimo ?? v.reduce(math.min), hi = maximo ?? v.reduce(math.max);
    if (hi - lo < 1e-9) {
      lo -= 1;
      hi += 1;
    }
    Offset o(int i) => Offset(
          4 + i / (v.length - 1) * (size.width - 8),
          size.height - 4 - (v[i].clamp(lo, hi) - lo) / (hi - lo) * (size.height - 8),
        );
    final area = Path()..moveTo(o(0).dx, size.height);
    final linea = Path()..moveTo(o(0).dx, o(0).dy);
    for (var i = 0; i < v.length; i++) {
      area.lineTo(o(i).dx, o(i).dy);
      if (i > 0) linea.lineTo(o(i).dx, o(i).dy);
    }
    area
      ..lineTo(o(v.length - 1).dx, size.height)
      ..close();
    canvas.drawPath(area, Paint()..color = const Color(0x3313B8A6));
    canvas.drawPath(
        linea,
        Paint()
          ..color = acentoInterfaz
          ..strokeWidth = 2.2
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round);
    canvas.drawCircle(o(v.length - 1), 3.5, Paint()..color = textoPrincipal);
  }

  @override
  bool shouldRepaint(covariant _PintorMini o) => o.v != v;
}
