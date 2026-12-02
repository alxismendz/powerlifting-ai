/// Presentación de la evaluación técnica por repetición: escala de cada regla
/// (valor medido frente al umbral configurado), tempo y resumen de estados.
///
/// La app no decide si una regla se cumple: muestra el estado que calculó el
/// servidor. Si el umbral es `null` la regla llega como `no_configurado` y la
/// escala muestra solo la medida, sin zona válida.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../modelos/sesion_registrada.dart';
import '../tema/paleta.dart';
import 'catalogo_metricas.dart';
import 'estados_regla.dart';
import 'graficos.dart';
import 'panel_propuesta.dart' show EtiquetaBorrador;

/// Cuenta los estados de todas las reglas de varias repeticiones.
Map<String, int> contarEstados(Iterable<RepeticionRegistrada> reps) {
  final c = <String, int>{};
  for (final r in reps) {
    for (final regla in r.reglas) {
      c[regla.estado] = (c[regla.estado] ?? 0) + 1;
    }
  }
  return c;
}

/// Lado del eje en que está la zona que cumple, según el comparador.
/// `null` si no se conoce el comparador.
bool? zonaValidaALaDerecha(String comparador) => switch (comparador) {
      '>=' || '>' => true,
      '<=' || '<' => false,
      _ => null,
    };

class TarjetaRepeticion extends StatelessWidget {
  final RepeticionRegistrada repeticion;
  final bool expandida;
  const TarjetaRepeticion({super.key, required this.repeticion, this.expandida = false});

  @override
  Widget build(BuildContext context) {
    final r = repeticion;
    final conteos = contarEstados([r]);
    final c = r.caracteristicas;
    final otras = c.entries
        .where((e) =>
            !r.reglas.any((g) => _clave(g) == e.key) &&
            !const {'duration_s', 'time_to_critical_point_s', 'time_from_critical_point_s'}.contains(e.key))
        .toList();
    return Card(
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          initiallyExpanded: expandida,
          tilePadding: const EdgeInsets.symmetric(horizontal: 14),
          childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
          title: Text('Repetición ${r.indice}', style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 6),
            child: BarraEstados(conteos: conteos),
          ),
          children: [
            if (c['time_to_critical_point_s'] != null) ...[
              const _Subtitulo('Tempo'),
              BarraTempo(hasta: c['time_to_critical_point_s'], desde: c['time_from_critical_point_s']),
              const SizedBox(height: 12),
            ],
            const _Subtitulo('Criterios evaluados'),
            for (final regla in r.reglas) ...[
              EscalaRegla(regla: regla, valorAlternativo: c[_clave(regla)]),
              const SizedBox(height: 12),
            ],
            if (otras.isNotEmpty) ...[
              const _Subtitulo('Otras medidas de la repetición'),
              for (final e in otras) _FilaMedida(info: infoCaracteristica(e.key), clave: e.key, valor: e.value),
            ],
          ],
        ),
      ),
    );
  }
}

String _clave(ReglaEvaluada r) => r.caracteristica.isNotEmpty ? r.caracteristica : (caracteristicaDeRegla[r.id] ?? '');

class _Subtitulo extends StatelessWidget {
  final String texto;
  const _Subtitulo(this.texto);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(texto.toUpperCase(),
            style:
                const TextStyle(fontSize: 11, letterSpacing: 0.8, color: textoSecundario, fontWeight: FontWeight.w700)),
      );
}

class _FilaMedida extends StatelessWidget {
  final InfoMetrica? info;
  final String clave;
  final double? valor;
  const _FilaMedida({required this.info, required this.clave, required this.valor});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(children: [
          Expanded(child: Text(info?.nombre ?? clave, style: const TextStyle(fontSize: 12.5, color: textoSecundario))),
          Text(info?.formatear(valor) ?? (valor?.toStringAsFixed(2) ?? '—'),
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
        ]),
      );
}

/// Una regla: estado, tipo de criterio, valor medido sobre su eje y, si
/// existe, la línea del umbral con la zona que cumple sombreada.
class EscalaRegla extends StatelessWidget {
  final ReglaEvaluada regla;

  /// Valor de la característica si la regla no lo trae (p. ej. umbral null en
  /// sesiones antiguas).
  final double? valorAlternativo;

  const EscalaRegla({super.key, required this.regla, this.valorAlternativo});

  @override
  Widget build(BuildContext context) {
    final estado = estadoRegla(regla.estado);
    final info = infoCaracteristica(_clave(regla));
    final valor = regla.valor ?? valorAlternativo;
    final conEje = info != null && !info.minimo.isNaN;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: fondoOscuro,
        borderRadius: BorderRadius.circular(10),
        border: Border(left: BorderSide(color: estado.color, width: 3)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(child: Text(regla.descripcion, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600))),
          const SizedBox(width: 8),
          Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(estado.icono, size: 15, color: estado.color),
            const SizedBox(width: 4),
            Text(estado.nombre, style: TextStyle(fontSize: 12, color: estado.color, fontWeight: FontWeight.w700)),
          ]),
        ]),
        if (regla.esBorrador && regla.umbral != null)
          const Padding(
              padding: EdgeInsets.only(top: 4),
              child: Align(alignment: Alignment.centerLeft, child: EtiquetaBorrador())),
        const SizedBox(height: 2),
        Text(
            regla.tipo == 'reglamentario'
                ? 'Criterio reglamentario'
                : 'Criterio biomecánico (no es falta reglamentaria)',
            style: const TextStyle(fontSize: 11, color: textoSecundario)),
        const SizedBox(height: 8),
        if (conEje)
          SizedBox(
            height: 34,
            child: CustomPaint(
              painter: _PintorEscalaRegla(
                info: info,
                valor: valor,
                umbral: regla.umbral,
                referencia: regla.umbral == null ? regla.referenciaBorrador : null,
                derecha: zonaValidaALaDerecha(regla.comparador),
                color: estado.color,
              ),
            ),
          ),
        Row(children: [
          Expanded(
            child: Text(
              'Medido: ${info?.formatear(valor) ?? (valor?.toStringAsFixed(3) ?? '—')}'
              '${regla.umbral != null ? ' · umbral ${regla.comparador} ${info?.formatear(regla.umbral) ?? regla.umbral!.toStringAsFixed(2)}' : ''}',
              style: const TextStyle(fontSize: 12),
            ),
          ),
        ]),
        if (regla.umbral == null && regla.referenciaBorrador != null) ...[
          Text(
              'Umbral de muestreo (línea gris): ${regla.comparador} '
              '${info?.formatear(regla.referenciaBorrador) ?? regla.referenciaBorrador!.toStringAsFixed(2)} · '
              'referencia de muestra, sin veredicto',
              style: const TextStyle(fontSize: 11.5, color: colorAdvertencia)),
          if (regla.notaBorrador.isNotEmpty)
            Text(regla.notaBorrador, style: const TextStyle(fontSize: 11, color: textoSecundario, height: 1.3)),
        ] else if (regla.estado == 'no_configurado')
          const Text('Umbral pendiente de calibración: se muestra la medida, sin juicio.',
              style: TextStyle(fontSize: 11, color: textoSecundario)),
        if (regla.mensaje.isNotEmpty && regla.estado != 'no_configurado')
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(regla.mensaje,
                style: TextStyle(fontSize: 12, color: regla.estado == 'no_cumple' ? colorError : textoSecundario)),
          ),
      ]),
    );
  }
}

class _PintorEscalaRegla extends CustomPainter {
  final InfoMetrica info;
  final double? valor;
  final double? umbral;

  /// Referencia borrador: marca gris discontinua, sin zona válida.
  final double? referencia;
  final bool? derecha;
  final Color color;
  _PintorEscalaRegla(
      {required this.info,
      required this.valor,
      required this.umbral,
      this.referencia,
      required this.derecha,
      required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    const alto = 10.0;
    const y = 8.0;
    double x(double v) => info.fraccion(v) * size.width;
    final pista = RRect.fromRectAndRadius(Rect.fromLTWH(0, y, size.width, alto), const Radius.circular(5));
    canvas.drawRRect(pista, Paint()..color = const Color(0xFF34455E));

    final u = umbral;
    if (u != null) {
      final xu = x(u);
      final d = derecha;
      if (d != null) {
        final zona = d ? Rect.fromLTRB(xu, y, size.width, y + alto) : Rect.fromLTRB(0, y, xu, y + alto);
        canvas.save();
        canvas.clipRRect(pista);
        canvas.drawRect(zona, Paint()..color = acentoInterfaz.withValues(alpha: 0.35));
        canvas.restore();
      }
      canvas.drawLine(
          Offset(xu, 2),
          Offset(xu, y + alto + 4),
          Paint()
            ..color = textoPrincipal
            ..strokeWidth = 2);
    }
    final ref = referencia;
    if (ref != null) {
      final xr = x(ref);
      final gris = Paint()
        ..color = textoSecundario
        ..strokeWidth = 2;
      for (var yy = 0.0; yy < y + alto + 4; yy += 5) {
        canvas.drawLine(Offset(xr, yy), Offset(xr, math.min(yy + 3, y + alto + 4)), gris);
      }
    }
    if (info.tipo == TipoMetrica.bipolar && info.minimo < 0) {
      final x0 = x(0);
      canvas.drawLine(
          Offset(x0, y),
          Offset(x0, y + alto),
          Paint()
            ..color = textoSecundario
            ..strokeWidth = 1);
    }
    // Extremos del eje.
    for (final (v, izq) in [(info.minimo, true), (info.maximo, false)]) {
      final t = TextPainter(
        text: TextSpan(
            text: info.formatear(v),
            style: const TextStyle(fontFamily: fuenteGraficos, fontSize: 9, color: textoSecundario)),
        textDirection: TextDirection.ltr,
      )..layout();
      t.paint(canvas, Offset(izq ? 0 : size.width - t.width, y + alto + 3));
    }
    final v = valor;
    if (v != null) {
      final xv = x(v);
      final p = Path()
        ..moveTo(xv, y + alto / 2 + 1)
        ..lineTo(xv - 6, y - 6)
        ..lineTo(xv + 6, y - 6)
        ..close();
      canvas.drawPath(p, Paint()..color = color == textoSecundario ? textoPrincipal : color);
    }
  }

  @override
  bool shouldRepaint(covariant _PintorEscalaRegla o) => o.valor != valor || o.umbral != umbral || o.color != color;
}
