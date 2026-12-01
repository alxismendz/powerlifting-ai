/// Sesión con el servidor: captura la cámara, envía los fotogramas a la
/// laptop y muestra el esqueleto, las variables y la retroalimentación que
/// devuelve el backend.
library;

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

import '../camara/conversor_jpeg.dart';
import '../camara/rotacion.dart';
import '../config/ajustes_conexion.dart';
import '../modelos/resultado_analisis.dart';
import '../procesamiento/esqueleto_remoto.dart';
import '../red/cliente_stream.dart';
import '../red/cola_fotograma.dart';
import '../red/protocolo.dart';
import '../tema/paleta.dart';
import 'pantalla_resultados.dart';

class PantallaSesionRemota extends StatefulWidget {
  final AjustesConexion ajustes;
  final String ejercicio;

  const PantallaSesionRemota({super.key, required this.ajustes, required this.ejercicio});

  @override
  State<PantallaSesionRemota> createState() => _PantallaSesionRemotaState();
}

class _PantallaSesionRemotaState extends State<PantallaSesionRemota> with WidgetsBindingObserver {
  CameraController? _camara;
  List<CameraDescription> _camaras = [];
  CameraLensDirection _direccion = CameraLensDirection.back;
  ClienteStream? _cliente;
  final Stopwatch _reloj = Stopwatch();
  late final ColaFotograma _cola = ColaFotograma(fpsMaximo: widget.ajustes.fpsMaximo);
  double _conversionMs = 0;
  String? _error;

  String get _nombreEjercicio => ejerciciosDisponibles[widget.ejercicio] ?? widget.ejercicio;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _iniciar();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _liberarCamara();
    _cliente?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState estado) {
    // Igual que en el modo local: liberar la cámara en segundo plano.
    if (estado == AppLifecycleState.inactive || estado == AppLifecycleState.paused) {
      _liberarCamara();
    } else if (estado == AppLifecycleState.resumed && _camara == null) {
      _abrirCamara();
    }
  }

  Future<void> _iniciar() async {
    final cliente = ClienteStream(
      ajustes: widget.ajustes,
      ejercicio: widget.ejercicio,
      camara: _direccion == CameraLensDirection.front ? 'front' : 'back',
    );
    cliente.addListener(() {
      if (mounted) setState(() {});
    });
    cliente.alQuedarLibre = _enviarEnEspera;
    _cliente = cliente;
    await cliente.conectar();
    await _abrirCamara();
  }

  Future<void> _abrirCamara() async {
    try {
      _camaras = await availableCameras();
      final elegida = _camaras.firstWhere((c) => c.lensDirection == _direccion, orElse: () => _camaras.first);
      final controlador = CameraController(
        elegida,
        widget.ajustes.presetResolucion,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.nv21,
      );
      await controlador.initialize();
      _camara = controlador;
      _reloj.start();
      await controlador.startImageStream(_alRecibirImagen);
      if (mounted) setState(() => _error = null);
    } catch (e) {
      if (mounted) setState(() => _error = 'No se pudo iniciar la cámara: $e');
    }
  }

  Future<void> _liberarCamara() async {
    final c = _camara;
    _camara = null;
    if (c == null) return;
    if (c.value.isStreamingImages) await c.stopImageStream();
    await c.dispose();
  }

  /// Convierte el fotograma de la cámara aunque haya otro en vuelo: así la
  /// conversión a JPEG se solapa con la espera de la red (ver ColaFotograma).
  Future<void> _alRecibirImagen(CameraImage imagen) async {
    final cliente = _cliente;
    final camara = _camara;
    if (cliente == null || camara == null || cliente.estado != EstadoConexion.listo) return;
    final grados = gradosRotacion(camara.description, camara.value.deviceOrientation);
    if (grados == null) return;
    final ahora = _reloj.elapsedMilliseconds;
    if (!_cola.empezarCaptura(ahora)) return;
    final generacion = _cola.generacion;
    FotogramaListo? listo;
    try {
      final inicio = _reloj.elapsedMicroseconds;
      final jpeg = await ConversorJpeg.convertir(imagen, calidad: widget.ajustes.calidadJpeg);
      final conversionMs = (_reloj.elapsedMicroseconds - inicio) / 1000;
      _conversionMs = _conversionMs == 0 ? conversionMs : _conversionMs * 0.8 + conversionMs * 0.2;
      listo = FotogramaListo(
        jpeg: jpeg,
        rotacion: (grados + widget.ajustes.correccionRotacion) % 360,
        tsMs: ahora,
        conversionMs: conversionMs,
      );
    } catch (e) {
      if (mounted) setState(() => _error = 'Error al preparar el fotograma: $e');
    } finally {
      _cola.terminarCaptura(listo, generacion: generacion);
    }
    _enviarEnEspera();
  }

  /// Envía el fotograma ya convertido si el cliente está libre.
  void _enviarEnEspera() {
    final cliente = _cliente;
    if (cliente == null || !cliente.puedeEnviar || !_cola.hayEnEspera) return;
    final f = _cola.tomar(_reloj.elapsedMilliseconds);
    if (f == null) return; // demasiado antiguo: se convertirá uno nuevo
    if (!cliente.enviarFotograma(f.jpeg,
        rotacion: f.rotacion, ts: f.tsMs, conversionMs: f.conversionMs, descartadosCola: _cola.descartados)) {
      _cola.devolver(f);
    }
  }

  Future<void> _cambiarCamara() async {
    _direccion = _direccion == CameraLensDirection.back ? CameraLensDirection.front : CameraLensDirection.back;
    _cola.vaciar(); // no enviar un fotograma de la cámara anterior
    await _liberarCamara();
    await _abrirCamara();
  }

  Future<void> _finalizar() async {
    final resumen = await _cliente?.detener();
    await _liberarCamara();
    if (!mounted) return;
    final r = resumen ?? {};
    final variables = <String, double>{
      'Repeticiones': (r['repetitions'] as num? ?? 0).toDouble(),
      'Fotogramas analizados': (r['frames_received'] as num? ?? 0).toDouble(),
      'Detección de pose (%)': ((r['detection_rate'] as num? ?? 0) * 100).toDouble(),
      'Inferencia media (ms)': (r['mean_inference_ms'] as num? ?? 0).toDouble(),
    };
    final evaluacion = <String, String>{};
    (r['rules_summary'] as Map<String, dynamic>? ?? {}).forEach((regla, conteos) {
      evaluacion[regla] = (conteos as Map<String, dynamic>).entries.map((e) => '${e.key}: ${e.value}').join(', ');
    });
    final mensajes = <String>[
      if (r.isEmpty) 'No se recibió el resumen del servidor (conexión interrumpida).',
      if (r['counter_enabled'] == false)
        'El conteo de repeticiones está desactivado hasta calibrar los umbrales en el servidor '
            '(backend/core/exercises/${widget.ejercicio}/config.yaml).',
    ];
    await Navigator.of(context).pushReplacement(MaterialPageRoute(
      builder: (_) => PantallaResultados(
        nombreEjercicio: _nombreEjercicio,
        resultado: ResultadoAnalisis(variables: variables, evaluacion: evaluacion, mensajes: mensajes),
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final cliente = _cliente;
    final r = cliente?.ultimoResultado;
    return Scaffold(
      appBar: AppBar(
        title: Text(_nombreEjercicio),
        actions: [
          if (_camaras.length > 1)
            IconButton(icon: const Icon(Icons.cameraswitch), onPressed: _cambiarCamara),
        ],
      ),
      body: Column(children: [
        if (cliente != null) _barraEstado(cliente),
        if (_error != null || cliente?.mensajeError != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Text(_error ?? cliente!.mensajeError!, style: const TextStyle(color: Color(0xFFFFCDD2))),
          ),
        Expanded(child: Center(child: _vistaCamara(cliente))),
        if (r != null) _panelResultados(r),
      ]),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: const Color(0xFFFF5252),
        foregroundColor: Colors.white,
        onPressed: _finalizar,
        icon: const Icon(Icons.stop),
        label: const Text('Finalizar'),
      ),
    );
  }

  Widget _barraEstado(ClienteStream c) {
    final (texto, color) = switch (c.estado) {
      EstadoConexion.listo => ('Conectado (${c.motorPose})', turquesa),
      EstadoConexion.conectando => ('Conectando...', Colors.amber),
      EstadoConexion.reconectando => ('Reconectando...', Colors.amber),
      EstadoConexion.error => ('Error de conexión', const Color(0xFFFF5252)),
      EstadoConexion.desconectado => ('Desconectado', Colors.white54),
    };
    return Container(
      color: superficieOscura,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Row(children: [
        Icon(Icons.circle, size: 10, color: color),
        const SizedBox(width: 6),
        Expanded(child: Text(texto, style: const TextStyle(fontSize: 12))),
        Text('${c.fpsEfectivo.toStringAsFixed(1)} fps · ${c.latenciaMs.toStringAsFixed(0)} ms'
            ' · JPEG ${_conversionMs.toStringAsFixed(0)} ms'
            '${c.fotogramasPerdidos > 0 ? ' · perdidos ${c.fotogramasPerdidos}' : ''}'
            '${_cola.descartados > 0 ? ' · descartados ${_cola.descartados}' : ''}',
            style: const TextStyle(fontSize: 12, color: Colors.white70)),
      ]),
    );
  }

  Widget _vistaCamara(ClienteStream? cliente) {
    final c = _camara;
    if (c == null || !c.value.isInitialized) return const CircularProgressIndicator();
    final r = cliente?.ultimoResultado;
    // En vertical, la vista previa tiene relación de aspecto 1/aspectRatio.
    return AspectRatio(
      aspectRatio: 1 / c.value.aspectRatio,
      child: Stack(fit: StackFit.expand, children: [
        CameraPreview(c),
        if (r != null && r.detectado && cliente != null)
          CustomPaint(
            painter: PintorEsqueletoRemoto(
              puntos: r.puntos,
              conexiones: cliente.conexiones,
              espejar: c.description.lensDirection == CameraLensDirection.front,
            ),
          ),
      ]),
    );
  }

  Widget _panelResultados(ResultadoPose r) {
    final metricas = r.metricas.entries.where((e) => e.value != null).take(4);
    return Container(
      width: double.infinity,
      color: superficieOscura,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 72),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text(r.conteoActivo ? 'Repeticiones: ${r.repeticiones}' : 'Conteo sin calibrar',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const Spacer(),
          Text('Fase: ${r.fase} · ${r.estadoRepeticion.replaceAll('_', ' ')}',
              style: const TextStyle(color: turquesa)),
        ]),
        const SizedBox(height: 4),
        Wrap(
          spacing: 12,
          children: metricas.map((e) => Text('${e.key}: ${e.value!.toStringAsFixed(1)}',
              style: const TextStyle(fontSize: 12, color: Colors.white70))).toList(),
        ),
        if (!r.detectado) const Text('No se detecta a la persona', style: TextStyle(color: Colors.amber)),
        ...r.retroalimentacion.map((m) => Text('• $m', style: const TextStyle(color: Colors.amber))),
      ]),
    );
  }
}
