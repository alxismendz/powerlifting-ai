/// Resultados de una sesión: resumen calculado por el servidor y
/// visualizaciones para revisar la técnica (evolución de cada variable,
/// rango de movimiento observado y evaluación de cada repetición).
///
/// La app no evalúa la técnica por su cuenta: dibuja lo que envió el servidor
/// (evaluación con una única fuente de verdad en el backend).
library;

import 'package:flutter/material.dart';

import '../modelos/sesion_registrada.dart';
import '../tema/paleta.dart';
import '../visualizacion/catalogo_metricas.dart';
import '../visualizacion/evaluacion_reglas.dart';
import '../visualizacion/graficos.dart';
import '../visualizacion/panel_propuesta.dart';
import '../visualizacion/registro_sesion.dart';
import 'pantalla_guia_metricas.dart';

class PantallaResultados extends StatefulWidget {
  final String ejercicio;
  final String? vista;
  final String nombreEjercicio;

  /// Mensaje `summary` del servidor, o `null` si la conexión se interrumpió.
  final Map<String, dynamic>? resumen;
  final RegistroSesion registro;

  const PantallaResultados({
    super.key,
    required this.ejercicio,
    this.vista,
    required this.nombreEjercicio,
    required this.resumen,
    required this.registro,
  });

  @override
  State<PantallaResultados> createState() => _PantallaResultadosState();
}

class _PantallaResultadosState extends State<PantallaResultados> {
  late final List<InfoMetrica> _metricas = metricasDe(widget.ejercicio, widget.vista);
  late String _seleccionada = _metricas.isEmpty ? '' : _metricas.first.clave;

  List<RepeticionRegistrada> get _repeticiones => (widget.resumen?['reps'] as List<dynamic>? ?? [])
      .map((r) => RepeticionRegistrada.desdeJson(r as Map<String, dynamic>))
      .toList();

  @override
  Widget build(BuildContext context) {
    final r = widget.resumen ?? const {};
    final reg = widget.registro;
    final reps = _repeticiones;
    final conteoActivo = r['counter_enabled'] == true;
    final experimental = r['counter_status'] == 'experimental';
    final deteccion = (r['detection_rate'] as num?)?.toDouble();
    final ventana = r['active_window'] as Map<String, dynamic>?;
    final duracionSerie = (ventana?['duration_s'] as num?)?.toDouble();
    final duracion = duracionSerie ?? (r['duration_s'] as num?)?.toDouble() ?? reg.duracionS;
    final t0 = reg.t0S;
    final intervalos = [
      for (final rep in reps)
        if (t0 != null && rep.inicioT != null && rep.finT != null)
          IntervaloGrafica(rep.inicioT! - t0, rep.finT! - t0, 'R${rep.indice}'),
    ];
    final info = infoMetrica(widget.ejercicio, _seleccionada, widget.vista);
    final inferior = MediaQuery.paddingOf(context).bottom;

    return Scaffold(
      appBar: AppBar(
        title: Text('Resultados · ${widget.nombreEjercicio}'),
        actions: [
          IconButton(
            tooltip: 'Cómo leer el análisis',
            icon: const Icon(Icons.help_outline),
            onPressed: () => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => PantallaGuiaMetricas(ejercicioInicial: widget.ejercicio, vistaInicial: widget.vista))),
          ),
        ],
      ),
      body: ListView(padding: EdgeInsets.fromLTRB(16, 8, 16, 24 + inferior), children: [
        if (widget.resumen == null)
          const _Aviso('No se recibió el resumen del servidor (conexión interrumpida). Se muestran solo '
              'las variables recibidas durante la sesión.'),
        _MosaicoCifras(cifras: [
          (
            'Repeticiones',
            conteoActivo ? '${r['repetitions'] ?? 0}' : '—',
            conteoActivo ? (experimental ? 'experimental, no validado' : null) : 'conteo sin calibrar'
          ),
          ('Fotogramas', '${r['frames_received'] ?? reg.fotogramas}', null),
          ('Persona detectada', deteccion == null ? '—' : '${(deteccion * 100).toStringAsFixed(0)} %', null),
          (
            duracionSerie != null ? 'Duración de la serie' : 'Duración',
            '${duracion.toStringAsFixed(0)} s',
            duracionSerie != null ? 'sin el tiempo antes y después' : null
          ),
        ]),
        if (!conteoActivo && widget.resumen != null)
          _Aviso('El conteo de repeticiones está desactivado hasta calibrar y validar sus umbrales '
              '(backend/core/exercises/${widget.ejercicio}/config.yaml). Sin repeticiones no hay '
              'evaluación por criterio; las variables de abajo sí son medidas reales de la sesión.'),
        if (conteoActivo && experimental)
          const _Aviso('Conteo experimental: sus umbrales salen de una calibración con videos públicos y '
              'aún no están validados con deportistas. Revisa que el número de repeticiones coincida con lo '
              'que hiciste.'),
        const SizedBox(height: 18),
        PanelPropuesta(ejercicio: widget.ejercicio, vista: widget.vista, repeticiones: reps, registro: reg),
        const SizedBox(height: 18),
        const _Titulo('Evolución del movimiento', 'Cada variable a lo largo de la sesión.'),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final m in _metricas)
            ChoiceChip(
              label: Text(m.nombreCorto),
              selected: m.clave == _seleccionada,
              onSelected: (_) => setState(() => _seleccionada = m.clave),
            ),
        ]),
        const SizedBox(height: 10),
        if (info != null) ...[
          GraficaSerie(
              info: info, serie: _recortar(reg.serie(info.clave), ventana, t0), alto: 190, intervalos: intervalos),
          if (ventana != null && t0 != null)
            const Text(
                'Se muestra solo la serie: desde 1 s antes de la primera repetición hasta 1 s después de la última.',
                style: TextStyle(fontSize: 11, color: textoSecundario)),
          const SizedBox(height: 4),
          Text(info.descripcion, style: const TextStyle(fontSize: 12, color: textoSecundario, height: 1.35)),
        ],
        const SizedBox(height: 22),
        const _Titulo('Rango de movimiento observado', 'Mínimo y máximo de cada variable durante la sesión.'),
        for (final m in _metricas) ...[
          BarraRango(info: m, rango: reg.rango(m.clave), cobertura: reg.cobertura(m.clave)),
          const SizedBox(height: 14),
        ],
        const SizedBox(height: 8),
        _Titulo('Evaluación por repetición',
            reps.isEmpty ? 'No se completó ninguna repetición evaluable en esta sesión.' : 'Estado de cada criterio.'),
        if (reps.isNotEmpty) ...[
          BarraEstados(conteos: contarEstados(reps)),
          const SizedBox(height: 10),
          for (final (i, rep) in reps.indexed) TarjetaRepeticion(repeticion: rep, expandida: i == 0),
        ],
        const SizedBox(height: 18),
        const TarjetaLimitaciones(),
      ]),
    );
  }
}

class _Titulo extends StatelessWidget {
  final String titulo;
  final String subtitulo;
  const _Titulo(this.titulo, this.subtitulo);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(titulo, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
          const SizedBox(height: 2),
          Text(subtitulo, style: const TextStyle(fontSize: 12.5, color: textoSecundario)),
        ]),
      );
}

class _Aviso extends StatelessWidget {
  final String texto;
  const _Aviso(this.texto);
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(top: 10),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: colorAdvertencia.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: colorAdvertencia.withValues(alpha: 0.5)),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Icon(Icons.info_outline, color: colorAdvertencia, size: 18),
          const SizedBox(width: 8),
          Expanded(child: Text(texto, style: const TextStyle(fontSize: 12.5, height: 1.35))),
        ]),
      );
}

class _MosaicoCifras extends StatelessWidget {
  final List<(String, String, String?)> cifras;
  const _MosaicoCifras({required this.cifras});
  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final ancho = (c.maxWidth - 8) / 2;
        return Wrap(spacing: 8, runSpacing: 8, children: [
          for (final (etiqueta, valor, nota) in cifras)
            Container(
              width: ancho,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(color: superficieOscura, borderRadius: BorderRadius.circular(12)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(etiqueta, style: const TextStyle(fontSize: 11.5, color: textoSecundario)),
                Text(valor, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                if (nota != null) Text(nota, style: const TextStyle(fontSize: 10.5, color: colorAdvertencia)),
              ]),
            ),
        ]);
      });
}

class TarjetaLimitaciones extends StatelessWidget {
  const TarjetaLimitaciones({super.key});
  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Row(children: [
              Icon(Icons.info_outline, size: 18, color: colorAdvertencia),
              SizedBox(width: 8),
              Expanded(child: Text('Alcance y limitaciones', style: TextStyle(fontWeight: FontWeight.w700))),
            ]),
            const SizedBox(height: 8),
            for (final l in limitacionesSistema)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text('• $l', style: const TextStyle(fontSize: 12, color: textoSecundario, height: 1.35)),
              ),
          ]),
        ),
      );
}

/// Recorta la serie a la ventana activa que envía el servidor (tiempos en el
/// reloj del teléfono; `t0` convierte al eje de la gráfica).
List<(double, double?)> _recortar(List<(double, double?)> serie, Map<String, dynamic>? ventana, double? t0) {
  final ini = (ventana?['start_t'] as num?)?.toDouble();
  final fin = (ventana?['end_t'] as num?)?.toDouble();
  if (ini == null || fin == null || t0 == null) return serie;
  final recorte = [
    for (final p in serie)
      if (p.$1 >= ini - t0 && p.$1 <= fin - t0) p
  ];
  return recorte.length >= 2 ? recorte : serie;
}
