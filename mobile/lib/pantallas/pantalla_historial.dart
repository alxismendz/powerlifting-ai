/// Historial de sesiones guardadas en el servidor y detalle de cada una:
/// resumen, diagnóstico técnico de la captura y estado de cada regla por
/// repetición. Complemento: el deportista puede anotar el peso de la barra
/// con el que hizo la serie de cada sesión.
library;

import 'package:flutter/material.dart';

import '../config/ajustes_conexion.dart';
import '../modelos/sesion_registrada.dart';
import '../modelos/registro_cargas.dart';
import '../red/cliente_api.dart';
import '../red/protocolo.dart';
import '../tema/paleta.dart';
import '../visualizacion/evaluacion_reglas.dart';
import '../visualizacion/graficos.dart';
import '../visualizacion/panel_propuesta.dart';
import 'formulario_peso_sesion.dart';
import 'pantalla_resultados.dart' show TarjetaLimitaciones;

String _fechaCorta(DateTime? f) {
  if (f == null) return '—';
  String dos(int n) => n.toString().padLeft(2, '0');
  return '${dos(f.day)}/${dos(f.month)}/${f.year} ${dos(f.hour)}:${dos(f.minute)}';
}

String _nombreEjercicio(String id) => ejerciciosDisponibles[id] ?? id;

class PantallaHistorial extends StatefulWidget {
  final AjustesConexion ajustes;
  const PantallaHistorial({super.key, required this.ajustes});

  @override
  State<PantallaHistorial> createState() => _PantallaHistorialState();
}

class _PantallaHistorialState extends State<PantallaHistorial> {
  late Future<List<SesionResumida>> _sesiones;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  void _cargar() {
    _sesiones = listarSesiones(widget.ajustes.urlBase,
        token: widget.ajustes.token, bearer: widget.ajustes.tokenCuenta);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Historial de sesiones')),
      body: RefreshIndicator(
        onRefresh: () async {
          setState(_cargar);
          await _sesiones;
        },
        child: FutureBuilder<List<SesionResumida>>(
          future: _sesiones,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snap.hasError) {
              return ListView(padding: const EdgeInsets.all(24), children: [
                Text('No se pudo cargar el historial: ${snap.error}',
                    style: const TextStyle(color: colorError)),
              ]);
            }
            final lista = snap.data ?? [];
            if (lista.isEmpty) {
              return ListView(padding: const EdgeInsets.all(24), children: const [
                Text('Todavía no hay sesiones registradas en el servidor.'),
              ]);
            }
            return ListView.separated(
              itemCount: lista.length,
              separatorBuilder: (context, index) => const Divider(height: 1),
              itemBuilder: (context, i) {
                final s = lista[i];
                return ListTile(
                  title: Text(_nombreEjercicio(s.ejercicio)),
                  subtitle: Text([
                    _fechaCorta(s.inicio),
                    if (s.carga != null) textoKg(s.carga!.kg),
                    '${s.fotogramas} fotogramas',
                    s.motorPose,
                  ].join(' · ')),
                  trailing: Text(s.repeticiones == null ? '—' : '${s.repeticiones} rep.',
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                  onTap: () async {
                    await Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => PantallaDetalleSesion(ajustes: widget.ajustes, id: s.id),
                    ));
                    if (mounted) setState(_cargar); // por si se anotó un peso
                  },
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class PantallaDetalleSesion extends StatefulWidget {
  final AjustesConexion ajustes;
  final String id;
  const PantallaDetalleSesion({super.key, required this.ajustes, required this.id});

  @override
  State<PantallaDetalleSesion> createState() => _PantallaDetalleSesionState();
}

class _PantallaDetalleSesionState extends State<PantallaDetalleSesion> {
  late Future<SesionDetallada> _sesion;

  AjustesConexion get ajustes => widget.ajustes;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  void _cargar() {
    _sesion = detalleSesion(ajustes.urlBase, widget.id, token: ajustes.token, bearer: ajustes.tokenCuenta);
  }

  Future<void> _editarPeso(SesionDetallada s) async {
    final cuerpo = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: superficieOscura,
      builder: (_) => FormularioPesoSesion(repeticionesContadas: s.repeticionesContadas, actual: s.carga),
    );
    if (cuerpo == null || !mounted) return;
    try {
      await anotarPesoSesion(ajustes.urlBase, s.id, cuerpo, token: ajustes.token, bearer: ajustes.tokenCuenta);
      if (mounted) setState(_cargar);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('No se pudo guardar el peso: $e')));
      }
    }
  }

  Future<void> _borrarPeso(SesionDetallada s) async {
    try {
      await borrarPesoSesion(ajustes.urlBase, s.id, token: ajustes.token, bearer: ajustes.tokenCuenta);
      if (mounted) setState(_cargar);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('No se pudo borrar el peso: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Detalle de la sesión')),
      body: FutureBuilder<SesionDetallada>(
        future: _sesion,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Padding(
              padding: const EdgeInsets.all(24),
              child: Text('No se pudo cargar la sesión: ${snap.error}', style: const TextStyle(color: colorError)),
            );
          }
          final s = snap.data!;
          final d = s.diagnostico;
          final tiempos = d['timing_ms_mean'] as Map<String, dynamic>? ?? {};
          String fmt(dynamic v, [int dec = 1]) => v is num ? v.toStringAsFixed(dec) : '—';
          return ListView(
              padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.paddingOf(context).bottom),
              children: [
            Text('${_nombreEjercicio(s.ejercicio)} · ${_fechaCorta(s.inicio)}',
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            _fila('Fotogramas analizados', '${s.fotogramas}'),
            _fila('Detección de pose', s.tasaDeteccion == null ? '—' : '${(s.tasaDeteccion! * 100).toStringAsFixed(1)} %'),
            _fila('Inferencia media', '${fmt(s.inferenciaMediaMs)} ms'),
            _fila('Repeticiones registradas', '${s.repeticiones.length}'),
            const SizedBox(height: 8),
            TarjetaPesoSesion(carga: s.carga, alEditar: () => _editarPeso(s), alBorrar: () => _borrarPeso(s)),
            if (s.conteoActivo && s.estadoConteo == 'experimental')
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Text('Conteo experimental: sus umbrales aún no están validados.',
                    style: TextStyle(color: colorAdvertencia)),
              ),
            if (!s.conteoActivo)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Text('El conteo estaba desactivado: los umbrales del ejercicio aún no están calibrados.',
                    style: TextStyle(color: colorAdvertencia)),
              ),
            if (d.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text('Diagnóstico de la captura', style: Theme.of(context).textTheme.titleMedium),
              _fila('Fotogramas por segundo recibidos', fmt(d['received_fps'])),
              _fila('Resolución recibida', (d['input_sizes'] as Map?)?.keys.join(', ') ?? '—'),
              _fila('Rotaciones', (d['rotations'] as Map?)?.keys.map((r) => '$r°').join(', ') ?? '—'),
              _fila('JPEG medio', '${fmt(d['jpeg_kb_mean'])} KB'),
              _fila('Conversión JPEG (teléfono)', '${fmt(d['phone_jpeg_conversion_ms_mean'])} ms'),
              _fila('Ida y vuelta (teléfono)', '${fmt(d['phone_round_trip_ms_mean'])} ms'),
              _fila('Decodificación / pose / análisis',
                  '${fmt(tiempos['decode'])} / ${fmt(tiempos['inference'])} / ${fmt(tiempos['analysis'])} ms'),
            ],
            const SizedBox(height: 20),
            PanelPropuesta(ejercicio: s.ejercicio, repeticiones: s.repeticiones),
            const SizedBox(height: 20),
            Text('Evaluación por repetición', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            if (s.repeticiones.isEmpty)
              const Text('No hay repeticiones evaluadas en esta sesión.', style: TextStyle(color: textoSecundario))
            else ...[
              BarraEstados(conteos: contarEstados(s.repeticiones)),
              const SizedBox(height: 10),
              for (final (i, r) in s.repeticiones.indexed) TarjetaRepeticion(repeticion: r, expandida: i == 0),
            ],
            const SizedBox(height: 16),
            const TarjetaLimitaciones(),
          ]);
        },
      ),
    );
  }

  Widget _fila(String clave, String valor) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          Expanded(child: Text(clave, style: const TextStyle(color: textoSecundario))),
          Text(valor, style: const TextStyle(fontWeight: FontWeight.w600)),
        ]),
      );
}

/// Peso de la barra anotado en la sesión, o el botón para anotarlo.
class TarjetaPesoSesion extends StatelessWidget {
  final CargaSesion? carga;
  final VoidCallback alEditar;
  final VoidCallback alBorrar;
  const TarjetaPesoSesion({super.key, required this.carga, required this.alEditar, required this.alBorrar});

  @override
  Widget build(BuildContext context) {
    final c = carga;
    if (c == null) {
      return OutlinedButton.icon(
        key: const Key('boton_registrar_peso'),
        onPressed: alEditar,
        icon: const Icon(Icons.fitness_center),
        label: const Text('Registrar peso de la serie'),
      );
    }
    final detalle = [
      if (c.repeticiones != null) '${c.repeticiones} rep.${c.repeticionesCorregidas ? ' (corregidas)' : ''}',
      if (c.rpe != null) 'RPE ${c.rpe!.toStringAsFixed(c.rpe! % 1 == 0 ? 0 : 1)}',
      if (c.rmEstimado != null) '1RM estimado ${textoKg(c.rmEstimado!)}',
      if (c.notas != null) c.notas!,
    ].join(' · ');
    return Card(
      color: superficieOscura,
      margin: EdgeInsets.zero,
      child: ListTile(
        leading: const Icon(Icons.fitness_center, color: acentoInterfaz),
        title: Text('Peso: ${textoKg(c.kg)}', style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: detalle.isEmpty ? null : Text(detalle, style: const TextStyle(color: textoSecundario)),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          IconButton(tooltip: 'Editar peso', icon: const Icon(Icons.edit_outlined), onPressed: alEditar),
          IconButton(tooltip: 'Borrar peso', icon: const Icon(Icons.delete_outline), onPressed: alBorrar),
        ]),
      ),
    );
  }
}
