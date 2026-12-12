/// "Registro de pesos": el deportista anota las cargas con las que entrena
/// (ejercicio, kg, series, repeticiones, fecha) y ve cómo evolucionan.
///
/// Complemento fuera del alcance de la tesis: no usa la cámara ni el motor de
/// evaluación técnica. El 1RM es una estimación del servidor (Epley) y solo
/// aparece con series de pocas repeticiones.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../config/ajustes_conexion.dart';
import '../modelos/registro_cargas.dart';
import '../red/cliente_api.dart';
import '../red/protocolo.dart';
import '../tema/paleta.dart';

String _kg(double v) => '${v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1)} kg';
String _dm(DateTime f) => '${f.day.toString().padLeft(2, '0')}/${f.month.toString().padLeft(2, '0')}';
String _dma(DateTime f) => '${_dm(f)}/${f.year}';

/// Convierte "82,5" o "82.5" en número; `null` si no es válido.
double? leerNumero(String s) => double.tryParse(s.trim().replaceAll(',', '.'));

const Color _colorCarga = Color(0xFF338CED);
const Color _colorRm = acentoInterfaz;

class PantallaCargas extends StatefulWidget {
  final AjustesConexion ajustes;
  const PantallaCargas({super.key, required this.ajustes});

  @override
  State<PantallaCargas> createState() => _PantallaCargasState();
}

class _PantallaCargasState extends State<PantallaCargas> {
  Future<(ResumenCargas, List<CargaRegistrada>)>? _datos;
  List<Map<String, dynamic>>? _deportistas; // solo para el administrador
  String? _usuario;
  String _ejercicio = ejerciciosDisponibles.keys.first;

  AjustesConexion get _a => widget.ajustes;

  @override
  void initState() {
    super.initState();
    _cargar();
    listarDeportistasProgreso(_a.urlBase, token: _a.token, bearer: _a.tokenCuenta).then((d) {
      if (mounted && d != null) setState(() => _deportistas = d);
    }).catchError((_) {});
  }

  void _cargar() {
    _datos = Future.wait([
      resumenCargas(_a.urlBase, token: _a.token, bearer: _a.tokenCuenta, usuario: _usuario),
      listarCargas(_a.urlBase, token: _a.token, bearer: _a.tokenCuenta, usuario: _usuario),
    ]).then((r) => (r[0] as ResumenCargas, r[1] as List<CargaRegistrada>));
  }

  void _recargar() => setState(_cargar);

  Future<void> _anotar() async {
    final nueva = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: superficieOscura,
      builder: (_) => FormularioCarga(ejercicioInicial: _ejercicio),
    );
    if (nueva == null || !mounted) return;
    try {
      await registrarCarga(_a.urlBase, nueva, token: _a.token, bearer: _a.tokenCuenta);
      if (!mounted) return;
      setState(() {
        _ejercicio = nueva['exercise'] as String;
        _cargar();
      });
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Peso anotado')));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('No se pudo guardar: $e')));
      }
    }
  }

  Future<void> _borrar(CargaRegistrada c) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('¿Borrar esta anotación?'),
        content: Text('${ejerciciosDisponibles[c.ejercicio] ?? c.ejercicio}: ${_kg(c.kg)} · '
            '${c.series}×${c.repeticiones} · ${_dma(c.fecha)}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Borrar')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await borrarCarga(_a.urlBase, c.id, token: _a.token, bearer: _a.tokenCuenta);
      if (mounted) _recargar();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('No se pudo borrar: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Registro de pesos')),
      floatingActionButton: _usuario == null
          ? FloatingActionButton.extended(
              onPressed: _anotar, icon: const Icon(Icons.add), label: const Text('Anotar peso'))
          : null,
      body: RefreshIndicator(
        onRefresh: () async {
          _recargar();
          await _datos;
        },
        child: FutureBuilder<(ResumenCargas, List<CargaRegistrada>)>(
          future: _datos,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snap.hasError) {
              return ListView(padding: const EdgeInsets.all(24), children: [
                Text('No se pudo cargar el registro: ${snap.error}', style: const TextStyle(color: colorError)),
              ]);
            }
            final (resumen, cargas) = snap.data!;
            final ej = resumen.ejercicios[_ejercicio];
            final lista = cargas.where((c) => c.ejercicio == _ejercicio).toList();
            return ListView(
              padding: EdgeInsets.fromLTRB(16, 12, 16, 96 + MediaQuery.paddingOf(context).bottom),
              children: [
                if (_deportistas != null && _deportistas!.isNotEmpty) _selectorDeportista(),
                Wrap(spacing: 8, children: [
                  for (final e in ejerciciosDisponibles.entries)
                    ChoiceChip(
                      label: Text(e.value),
                      selected: e.key == _ejercicio,
                      onSelected: (_) => setState(() => _ejercicio = e.key),
                    ),
                ]),
                const SizedBox(height: 12),
                if (ej == null)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 24),
                    child: Text('Todavía no hay pesos anotados en este ejercicio. '
                        'Usa "Anotar peso" después de entrenar.'),
                  )
                else
                  _ResumenEjercicio(ej: ej, resumen: resumen),
                if (lista.isNotEmpty) ...[
                  const SizedBox(height: 18),
                  Text('Anotaciones', style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 6),
                  for (final c in lista) _TarjetaCarga(carga: c, alBorrar: () => _borrar(c)),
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
                child: Text('${d['name']}', overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (v) => setState(() {
            _usuario = v;
            _cargar();
          }),
        ),
      );
}

class _ResumenEjercicio extends StatelessWidget {
  final ResumenEjercicioCargas ej;
  final ResumenCargas resumen;
  const _ResumenEjercicio({required this.ej, required this.resumen});

  @override
  Widget build(BuildContext context) {
    final cambio = ej.cambioCargaMax;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('${ej.registros} anotaciones en ${ej.dias.length} días', style: const TextStyle(color: textoSecundario)),
      const SizedBox(height: 10),
      GraficaCargas(dias: ej.dias),
      const SizedBox(height: 6),
      const Row(children: [
        _Leyenda(color: _colorCarga, texto: 'Carga máxima del día'),
        SizedBox(width: 16),
        _Leyenda(color: _colorRm, texto: '1RM estimado', discontinua: true),
      ]),
      const SizedBox(height: 10),
      _Fila('Mejor carga', '${_kg(ej.mejorCarga.kg)} (${_dma(ej.mejorCarga.fecha)})'),
      _Fila('Mejor 1RM estimado', ej.mejorRm == null ? '—' : '${_kg(ej.mejorRm!.kg)} (${_dma(ej.mejorRm!.fecha)})'),
      if (cambio != null)
        _Fila('Carga máxima: primer vs último día', '${cambio >= 0 ? '+' : '−'}${_kg(cambio.abs())}',
            color: cambio > 0 ? acentoInterfaz : (cambio < 0 ? colorError : null)),
      const SizedBox(height: 12),
      Card(
        color: superficieElevada,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Text(
            '1RM estimado con ${resumen.formula}, solo con series de hasta ${resumen.maxReps1rm} repeticiones. '
            '${resumen.nota}',
            style: const TextStyle(color: colorAdvertencia, fontSize: 12),
          ),
        ),
      ),
    ]);
  }
}

class _TarjetaCarga extends StatelessWidget {
  final CargaRegistrada carga;
  final VoidCallback alBorrar;
  const _TarjetaCarga({required this.carga, required this.alBorrar});

  @override
  Widget build(BuildContext context) {
    final c = carga;
    final extra = [
      if (c.rpe != null) 'RPE ${c.rpe!.toStringAsFixed(c.rpe! % 1 == 0 ? 0 : 1)}',
      if (c.rmEstimado != null) '1RM est. ${_kg(c.rmEstimado!)}',
      if (c.notas != null) c.notas!,
    ].join(' · ');
    return Card(
      color: superficieOscura,
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: ListTile(
        dense: true,
        title: Text('${_kg(c.kg)}  ·  ${c.series} × ${c.repeticiones}'),
        subtitle: Text([_dma(c.fecha), if (extra.isNotEmpty) extra].join(' · '),
            style: const TextStyle(color: textoSecundario)),
        trailing: IconButton(tooltip: 'Borrar', icon: const Icon(Icons.delete_outline), onPressed: alBorrar),
      ),
    );
  }
}

class _Leyenda extends StatelessWidget {
  final Color color;
  final String texto;
  final bool discontinua;
  const _Leyenda({required this.color, required this.texto, this.discontinua = false});

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: discontinua ? 6 : 14, height: 3, color: color),
        if (discontinua) ...[const SizedBox(width: 2), Container(width: 6, height: 3, color: color)],
        const SizedBox(width: 6),
        Text(texto, style: const TextStyle(color: textoSecundario, fontSize: 12)),
      ]);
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

/// Formulario para anotar un peso. Devuelve el JSON listo para enviar.
class FormularioCarga extends StatefulWidget {
  final String ejercicioInicial;
  final DateTime? hoy; // para pruebas
  const FormularioCarga({super.key, required this.ejercicioInicial, this.hoy});

  @override
  State<FormularioCarga> createState() => _FormularioCargaState();
}

class _FormularioCargaState extends State<FormularioCarga> {
  final _form = GlobalKey<FormState>();
  final _kgCtrl = TextEditingController();
  final _seriesCtrl = TextEditingController(text: '1');
  final _repsCtrl = TextEditingController();
  final _rpeCtrl = TextEditingController();
  final _notasCtrl = TextEditingController();
  late String _ejercicio = widget.ejercicioInicial;
  late DateTime _fecha = widget.hoy ?? DateTime.now();

  @override
  void dispose() {
    for (final c in [_kgCtrl, _seriesCtrl, _repsCtrl, _rpeCtrl, _notasCtrl]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _entero(String? v, int min, int max) {
    final n = int.tryParse((v ?? '').trim());
    return n == null || n < min || n > max ? 'Entre $min y $max' : null;
  }

  Future<void> _elegirFecha() async {
    final hoy = widget.hoy ?? DateTime.now();
    final f =
        await showDatePicker(context: context, initialDate: _fecha, firstDate: DateTime(hoy.year - 5), lastDate: hoy);
    if (f != null) setState(() => _fecha = f);
  }

  void _guardar() {
    if (!_form.currentState!.validate()) return;
    final rpe = leerNumero(_rpeCtrl.text);
    Navigator.pop(
        context,
        cargaAJson(
          ejercicio: _ejercicio,
          kg: leerNumero(_kgCtrl.text)!,
          series: int.parse(_seriesCtrl.text.trim()),
          repeticiones: int.parse(_repsCtrl.text.trim()),
          fecha: _fecha,
          rpe: rpe,
          notas: _notasCtrl.text,
        ));
  }

  @override
  Widget build(BuildContext context) {
    const numerico = TextInputType.numberWithOptions(decimal: true);
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: Form(
        key: _form,
        child: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
            Text('Anotar peso', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _ejercicio,
              decoration: const InputDecoration(labelText: 'Ejercicio'),
              items: [
                for (final e in ejerciciosDisponibles.entries) DropdownMenuItem(value: e.key, child: Text(e.value)),
              ],
              onChanged: (v) => setState(() => _ejercicio = v ?? _ejercicio),
            ),
            TextFormField(
              key: const Key('campo_kg'),
              controller: _kgCtrl,
              keyboardType: numerico,
              decoration: const InputDecoration(labelText: 'Peso (kg)'),
              validator: (v) {
                final n = leerNumero(v ?? '');
                return n == null || n <= 0 || n > 600 ? 'Escribe un peso entre 0 y 600 kg' : null;
              },
            ),
            Row(children: [
              Expanded(
                child: TextFormField(
                  key: const Key('campo_series'),
                  controller: _seriesCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Series'),
                  validator: (v) => _entero(v, 1, 20),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextFormField(
                  key: const Key('campo_reps'),
                  controller: _repsCtrl,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Repeticiones'),
                  validator: (v) => _entero(v, 1, 50),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextFormField(
                  controller: _rpeCtrl,
                  keyboardType: numerico,
                  decoration: const InputDecoration(labelText: 'RPE (opcional)'),
                  validator: (v) {
                    if ((v ?? '').trim().isEmpty) return null;
                    final n = leerNumero(v!);
                    return n == null || n < 1 || n > 10 ? 'Entre 1 y 10' : null;
                  },
                ),
              ),
            ]),
            TextFormField(
              controller: _notasCtrl,
              maxLength: 200,
              decoration: const InputDecoration(labelText: 'Notas (opcional)'),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.event),
              title: Text('Fecha: ${_dma(_fecha)}'),
              trailing: TextButton(onPressed: _elegirFecha, child: const Text('Cambiar')),
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
                key: const Key('boton_guardar_carga'),
                onPressed: _guardar,
                icon: const Icon(Icons.save),
                label: const Text('Guardar')),
          ]),
        ),
      ),
    );
  }
}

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
    ], _colorRm, discontinua: true);
    serie([for (final d in dias) Offset(px(d.fecha), py(d.cargaMax))], _colorCarga);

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
