/// "Mi progreso": evolución del deportista sesión a sesión, por ejercicio.
///
/// Muestra lo que calcula el servidor (`/api/v1/progress`): repeticiones sin
/// fallas por sesión, su tendencia y una proyección con su margen de error,
/// y la tasa de falla de cada regla. Todo es experimental: los umbrales están
/// en borrador y la tendencia se oculta cuando no hay datos suficientes.
///
/// Complemento: debajo, en una gráfica aparte, el peso que el deportista
/// anotó en cada sesión (carga máxima y 1RM estimado por día).
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../compartir/pantalla_compartir_historia.dart';
import '../config/ajustes_conexion.dart';
import '../modelos/informe_progreso.dart';
import '../modelos/registro_cargas.dart';
import '../red/cliente_api.dart';
import '../red/protocolo.dart';
import '../tema/paleta.dart';
import '../visualizacion/grafica_cargas.dart';
import 'formulario_peso_sesion.dart' show textoKg;

String _pct(double? v) => v == null ? '—' : '${(v * 100).toStringAsFixed(0)} %';
String _pp(double v) => '${v >= 0 ? '+' : '−'}${(v.abs() * 100).toStringAsFixed(1)} pp';
String _dm(DateTime f) => '${f.day.toString().padLeft(2, '0')}/${f.month.toString().padLeft(2, '0')}';

Color _colorInterpretacion(String i) => switch (i) {
      'mejora' => acentoInterfaz,
      'empeora' => colorError,
      _ => textoSecundario,
    };

class PantallaProgreso extends StatefulWidget {
  final AjustesConexion ajustes;
  const PantallaProgreso({super.key, required this.ajustes});

  @override
  State<PantallaProgreso> createState() => _PantallaProgresoState();
}

class _PantallaProgresoState extends State<PantallaProgreso> {
  Future<InformeProgreso>? _informe;
  List<Map<String, dynamic>>? _deportistas; // solo para el administrador
  String? _usuario;
  String? _ejercicio;

  @override
  void initState() {
    super.initState();
    _cargar();
    listarDeportistasProgreso(widget.ajustes.urlBase, token: widget.ajustes.token, bearer: widget.ajustes.tokenCuenta)
        .then((d) {
      if (mounted && d != null) setState(() => _deportistas = d.where((x) => (x['sessions'] ?? 0) > 0).toList());
    }).catchError((_) {});
  }

  void _cargar() {
    _informe = obtenerProgreso(widget.ajustes.urlBase,
            token: widget.ajustes.token, bearer: widget.ajustes.tokenCuenta, usuario: _usuario)
        .then(InformeProgreso.desdeJson);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Mi progreso')),
      body: RefreshIndicator(
        onRefresh: () async {
          setState(_cargar);
          await _informe;
        },
        child: FutureBuilder<InformeProgreso>(
          future: _informe,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snap.hasError) {
              return ListView(padding: const EdgeInsets.all(24), children: [
                Text('No se pudo cargar el progreso: ${snap.error}', style: const TextStyle(color: colorError)),
              ]);
            }
            final inf = snap.data!;
            final ids = inf.ejercicios.keys.toList();
            final actual = ids.contains(_ejercicio) ? _ejercicio! : (ids.isEmpty ? null : ids.first);
            return ListView(
              padding: EdgeInsets.fromLTRB(16, 12, 16, 16 + MediaQuery.paddingOf(context).bottom),
              children: [
                if (_deportistas != null && _deportistas!.isNotEmpty) _selectorDeportista(),
                if (actual == null)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Text('Todavía no hay sesiones registradas para este deportista.'),
                  )
                else ...[
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final id in ids)
                        ChoiceChip(
                          label: Text(ejerciciosDisponibles[id] ?? id),
                          selected: id == actual,
                          onSelected: (_) => setState(() => _ejercicio = id),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  // Complemento: historia para redes sociales con este ejercicio.
                  Align(
                    alignment: Alignment.centerLeft,
                    child: FilledButton.tonalIcon(
                      onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                          builder: (_) => PantallaCompartirHistoria(informe: inf, ejercicio: actual))),
                      icon: const Icon(Icons.ios_share),
                      label: const Text('Compartir historia'),
                    ),
                  ),
                  const SizedBox(height: 12),
                  _ContenidoEjercicio(ej: inf.ejercicios[actual]!, informe: inf),
                ],
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _selectorDeportista() => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: DropdownButtonFormField<String?>(
          initialValue: _usuario,
          decoration: const InputDecoration(labelText: 'Deportista (administrador)'),
          items: [
            const DropdownMenuItem<String?>(value: null, child: Text('Mi cuenta')),
            for (final d in _deportistas!)
              DropdownMenuItem<String?>(
                value: d['user_id'] as String,
                child: Text('${d['name']} (${d['sessions']} sesiones)', overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (v) => setState(() {
            _usuario = v;
            _cargar();
          }),
        ),
      );
}

class _ContenidoEjercicio extends StatelessWidget {
  final EjercicioProgreso ej;
  final InformeProgreso informe;
  const _ContenidoEjercicio({required this.ej, required this.informe});

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context).textTheme;
    final t = ej.sinFallas;
    final p = t.proyeccion;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('${ej.totalSesiones} sesiones · ${ej.repeticiones} repeticiones (${ej.evaluadas} evaluadas)',
          style: const TextStyle(color: textoSecundario)),
      if (ej.sesionesValidas < ej.totalSesiones)
        Text(
            '${ej.totalSesiones - ej.sesionesValidas} sesiones con menos de ${informe.minRepeticionesSesion} '
            'repeticiones evaluadas no cuentan para la tendencia.',
            style: const TextStyle(color: textoSecundario, fontSize: 12)),
      const SizedBox(height: 14),
      Text('Repeticiones sin fallas por sesión', style: tema.titleMedium),
      const SizedBox(height: 8),
      GraficaProgreso(ejercicio: ej),
      const SizedBox(height: 10),
      if (t.disponible) ...[
        _Fila('Tendencia', '${_pp(t.pendienteSemana!)} por semana', color: _colorInterpretacion(t.interpretacion)),
        _Fila('Margen (IC 95 %)', '${_pp(t.icMin!)} a ${_pp(t.icMax!)}'),
        _Fila('Lectura', textoInterpretacion[t.interpretacion] ?? t.interpretacion,
            color: _colorInterpretacion(t.interpretacion)),
        if (p.disponible)
          _Fila('Proyección al ${p.fecha ?? ''}', '${_pct(p.valor)} (entre ${_pct(p.minimo)} y ${_pct(p.maximo)})')
        else
          Text('Sin proyección: ${p.motivo}', style: const TextStyle(color: textoSecundario, fontSize: 12)),
      ] else
        Text('Sin tendencia: ${t.motivo}', style: const TextStyle(color: textoSecundario)),
      if (ej.mitadesDisponibles)
        _Fila('Primeras ${ej.sesionesPorMitad} vs últimas ${ej.sesionesPorMitad} sesiones',
            '${_pct(ej.sinFallasPrimera)} → ${_pct(ej.sinFallasSegunda)}'),
      const SizedBox(height: 18),
      SeccionPesoProgreso(cargas: informe.cargas, ejercicio: ej.id),
      const SizedBox(height: 18),
      Text('Por regla', style: tema.titleMedium),
      const SizedBox(height: 6),
      for (final r in ej.reglas) _TarjetaRegla(regla: r),
      if (ej.veredictosReevaluados > 0)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
              '${ej.veredictosReevaluados} veredictos antiguos se recalcularon con el umbral vigente para '
              'comparar todas las sesiones con el mismo criterio.',
              style: const TextStyle(color: textoSecundario, fontSize: 12)),
        ),
      const SizedBox(height: 16),
      Card(
        color: superficieElevada,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Text(
            'Experimental. ${informe.nota} La tendencia necesita al menos ${informe.minSesionesTendencia} sesiones '
            'válidas y la proyección, sesiones que abarquen al menos ${informe.minDiasProyeccion.toStringAsFixed(0)} días.',
            style: const TextStyle(color: colorAdvertencia, fontSize: 12),
          ),
        ),
      ),
    ]);
  }
}

class _TarjetaRegla extends StatelessWidget {
  final ReglaProgreso regla;
  const _TarjetaRegla({required this.regla});

  @override
  Widget build(BuildContext context) {
    final String detalle;
    final Color color;
    if (regla.soloReferencia) {
      final v = regla.valorMedio;
      detalle = 'Solo referencia (sin veredicto). Valor medio: '
          '${v.disponible ? (textoInterpretacion[v.interpretacion] ?? '').toLowerCase() : 'datos insuficientes'}';
      color = textoSecundario;
    } else {
      final t = regla.tasaFalla;
      final mitades =
          regla.fallaPrimera == null ? '' : 'Fallas: ${_pct(regla.fallaPrimera)} → ${_pct(regla.fallaSegunda)}. ';
      detalle = '$mitades${t.disponible ? '${_pp(t.pendienteSemana!)} por semana · '
          '${(textoInterpretacion[t.interpretacion] ?? '').toLowerCase()}' : 'Tendencia: datos insuficientes'}';
      color = _colorInterpretacion(t.interpretacion);
    }
    return Card(
      color: superficieOscura,
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: ListTile(
        dense: true,
        title: Text(regla.descripcion),
        subtitle: Text(detalle, style: TextStyle(color: color)),
      ),
    );
  }
}

class _Fila extends StatelessWidget {
  final String clave;
  final String valor;
  final Color? color;
  const _Fila(this.clave, this.valor, {this.color});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          Expanded(child: Text(clave, style: const TextStyle(color: textoSecundario))),
          Flexible(
            child: Text(valor, textAlign: TextAlign.end, style: TextStyle(fontWeight: FontWeight.w600, color: color)),
          ),
        ]),
      );
}

/// % de repeticiones sin fallas por sesión, recta de tendencia y proyección
/// con su intervalo de predicción del 95 %.
class GraficaProgreso extends StatelessWidget {
  final EjercicioProgreso ejercicio;
  final double alto;
  const GraficaProgreso({super.key, required this.ejercicio, this.alto = 190});

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Gráfica de repeticiones sin fallas por sesión',
        child: SizedBox(
          height: alto,
          width: double.infinity,
          child: CustomPaint(painter: _PintorProgreso(ejercicio)),
        ),
      );
}

class _PintorProgreso extends CustomPainter {
  final EjercicioProgreso ej;
  _PintorProgreso(this.ej);

  static const Color _serie = Color(0xFF338CED);

  TextPainter _texto(String s, {double tam = 10, Color color = textoSecundario}) => TextPainter(
        text: TextSpan(text: s, style: TextStyle(fontSize: tam, color: color, fontFamily: fuenteGraficos)),
        textDirection: TextDirection.ltr,
      )..layout();

  @override
  void paint(Canvas canvas, Size size) {
    final area = Rect.fromLTRB(36, 6, size.width - 8, size.height - 18);
    canvas.drawRRect(RRect.fromRectAndRadius(area, const Radius.circular(6)), Paint()..color = fondoOscuro);
    final validas = ej.validas.where((s) => s.dia != null && s.tasaSinFallas != null).toList();
    if (validas.isEmpty) {
      final t = _texto('Sin sesiones con suficientes repeticiones evaluadas', tam: 11);
      t.paint(canvas, area.center - Offset(t.width / 2, t.height / 2));
      return;
    }
    final t = ej.sinFallas;
    final p = t.proyeccion;
    final diaFin = math.max(validas.last.dia!, p.disponible ? p.dia! : 0);
    final span = math.max(diaFin, 1.0);
    double px(double d) => area.left + 8 + d / span * (area.width - 16);
    double py(double v) => area.bottom - v.clamp(0, 1) * area.height;

    final rejilla = Paint()
      ..color = superficieElevada
      ..strokeWidth = 1;
    for (var i = 0; i <= 4; i++) {
      final y = py(i / 4);
      canvas.drawLine(Offset(area.left, y), Offset(area.right, y), rejilla);
      final e = _texto('${i * 25}');
      e.paint(canvas, Offset(area.left - e.width - 4, y - e.height / 2));
    }

    if (t.disponible && t.intercepto != null) {
      final b = t.pendienteSemana! / 7;
      final d0 = validas.first.dia!, d1 = validas.last.dia!;
      final linea = Paint()
        ..color = textoSecundario
        ..strokeWidth = 1.5;
      canvas.drawLine(Offset(px(d0), py(t.intercepto! + b * d0)), Offset(px(d1), py(t.intercepto! + b * d1)), linea);
      if (p.disponible) {
        final a = Offset(px(d1), py(t.intercepto! + b * d1));
        final z = Offset(px(p.dia!), py(p.valor!));
        const pasos = 14;
        for (var i = 0; i < pasos; i += 2) {
          canvas.drawLine(Offset.lerp(a, z, i / pasos)!, Offset.lerp(a, z, (i + 1) / pasos)!, linea);
        }
        final bar = Paint()
          ..color = textoPrincipal
          ..strokeWidth = 1.5;
        canvas.drawLine(Offset(z.dx, py(p.minimo!)), Offset(z.dx, py(p.maximo!)), bar);
        for (final v in [p.minimo!, p.maximo!]) {
          canvas.drawLine(Offset(z.dx - 5, py(v)), Offset(z.dx + 5, py(v)), bar);
        }
        canvas.drawCircle(z, 5, Paint()..color = textoPrincipal);
        final e = _texto(p.fecha == null ? 'proyección' : _dm(DateTime.parse(p.fecha!)));
        e.paint(canvas, Offset(math.min(z.dx - e.width / 2, area.right - e.width), area.bottom + 3));
      }
    }

    final camino = Path();
    for (final (i, s) in validas.indexed) {
      final o = Offset(px(s.dia!), py(s.tasaSinFallas!));
      i == 0 ? camino.moveTo(o.dx, o.dy) : camino.lineTo(o.dx, o.dy);
    }
    canvas.drawPath(
        camino,
        Paint()
          ..color = _serie
          ..strokeWidth = 2
          ..style = PaintingStyle.stroke);
    for (final s in validas) {
      final o = Offset(px(s.dia!), py(s.tasaSinFallas!));
      canvas.drawCircle(o, 5, Paint()..color = fondoOscuro);
      canvas.drawCircle(o, 4, Paint()..color = _serie);
    }
    final e0 = _texto(_dm(validas.first.fecha));
    e0.paint(canvas, Offset(px(validas.first.dia!) - 4, area.bottom + 3));
    if (validas.length > 1) {
      final e1 = _texto(_dm(validas.last.fecha));
      e1.paint(canvas, Offset(px(validas.last.dia!) - e1.width / 2, area.bottom + 3));
    }
  }

  @override
  bool shouldRepaint(covariant _PintorProgreso o) => o.ej != ej;
}

String _dma(DateTime f) => '${_dm(f)}/${f.year}';

/// Peso anotado en las sesiones del ejercicio: gráfica aparte de la técnica.
class SeccionPesoProgreso extends StatelessWidget {
  final ResumenCargas cargas;
  final String ejercicio;
  const SeccionPesoProgreso({super.key, required this.cargas, required this.ejercicio});

  @override
  Widget build(BuildContext context) {
    final c = cargas.ejercicios[ejercicio];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('Peso utilizado', style: Theme.of(context).textTheme.titleMedium),
      const SizedBox(height: 6),
      if (c == null)
        const Text('Todavía no hay peso anotado en estas sesiones. Anótalo en Historial de sesiones → '
            'detalle de la sesión → Registrar peso de la serie.',
            style: TextStyle(color: textoSecundario))
      else ...[
        Text('${c.sesionesConPeso} sesiones con peso en ${c.dias.length} días',
            style: const TextStyle(color: textoSecundario)),
        const SizedBox(height: 8),
        GraficaCargas(dias: c.dias),
        const SizedBox(height: 6),
        const Wrap(spacing: 16, children: [
          LeyendaCarga(color: colorCarga, texto: 'Carga máxima del día'),
          LeyendaCarga(color: colorRm, texto: '1RM estimado', discontinua: true),
        ]),
        const SizedBox(height: 8),
        _Fila('Mejor carga', '${textoKg(c.mejorCarga.kg)} (${_dma(c.mejorCarga.fecha)})'),
        _Fila('Mejor 1RM estimado',
            c.mejorRm == null ? '—' : '${textoKg(c.mejorRm!.kg)} (${_dma(c.mejorRm!.fecha)})'),
        if (c.cambioCargaMax != null)
          _Fila('Carga máxima: primer vs último día',
              '${c.cambioCargaMax! >= 0 ? '+' : '−'}${textoKg(c.cambioCargaMax!.abs())}',
              color: c.cambioCargaMax! > 0 ? acentoInterfaz : (c.cambioCargaMax! < 0 ? colorError : null)),
        const SizedBox(height: 4),
        Text('1RM estimado con ${cargas.formula}, solo con series de hasta ${cargas.maxReps1rm} repeticiones. '
            '${cargas.nota}',
            style: const TextStyle(color: textoSecundario, fontSize: 12)),
      ],
    ]);
  }
}
