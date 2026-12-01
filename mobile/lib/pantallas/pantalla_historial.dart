/// Historial de sesiones guardadas en el servidor y detalle de cada una:
/// resumen, diagnóstico técnico de la captura y estado de cada regla por
/// repetición.
library;

import 'package:flutter/material.dart';

import '../config/ajustes_conexion.dart';
import '../modelos/sesion_registrada.dart';
import '../red/cliente_api.dart';
import '../red/protocolo.dart';
import '../tema/paleta.dart';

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
    _sesiones = listarSesiones(widget.ajustes.urlBase, token: widget.ajustes.token);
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
                  subtitle: Text('${_fechaCorta(s.inicio)} · ${s.fotogramas} fotogramas · ${s.motorPose}'),
                  trailing: Text(s.repeticiones == null ? '—' : '${s.repeticiones} rep.',
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => PantallaDetalleSesion(ajustes: widget.ajustes, id: s.id),
                  )),
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class PantallaDetalleSesion extends StatelessWidget {
  final AjustesConexion ajustes;
  final String id;
  const PantallaDetalleSesion({super.key, required this.ajustes, required this.id});

  static const Map<String, (String, Color)> _estados = {
    'cumple': ('Cumple', turquesa),
    'no_cumple': ('No cumple', colorError),
    'no_evaluable': ('No evaluable', colorAdvertencia),
    'no_configurado': ('Sin configurar', textoSecundario),
  };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Detalle de la sesión')),
      body: FutureBuilder<SesionDetallada>(
        future: detalleSesion(ajustes.urlBase, id, token: ajustes.token),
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
          return ListView(padding: const EdgeInsets.all(16), children: [
            Text('${_nombreEjercicio(s.ejercicio)} · ${_fechaCorta(s.inicio)}',
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            _fila('Fotogramas analizados', '${s.fotogramas}'),
            _fila('Detección de pose', s.tasaDeteccion == null ? '—' : '${(s.tasaDeteccion! * 100).toStringAsFixed(1)} %'),
            _fila('Inferencia media', '${fmt(s.inferenciaMediaMs)} ms'),
            _fila('Repeticiones registradas', '${s.repeticiones.length}'),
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
            for (final r in s.repeticiones) ...[
              const SizedBox(height: 16),
              Text('Repetición ${r.indice}', style: Theme.of(context).textTheme.titleMedium),
              for (final regla in r.reglas)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(regla.descripcion),
                  subtitle: Text([
                    regla.tipo == 'reglamentario' ? 'Reglamentario' : 'Biomecánico',
                    if (regla.valor != null) 'valor ${regla.valor!.toStringAsFixed(2)}',
                    if (regla.umbral != null) 'umbral ${regla.umbral!.toStringAsFixed(2)}',
                    if (regla.mensaje.isNotEmpty) regla.mensaje,
                  ].join(' · ')),
                  trailing: Text(_estados[regla.estado]?.$1 ?? regla.estado,
                      style: TextStyle(color: _estados[regla.estado]?.$2, fontWeight: FontWeight.bold)),
                ),
            ],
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
