/// Sesión con el servidor: captura la cámara, envía los fotogramas a la
/// laptop y muestra el esqueleto, las variables y la retroalimentación que
/// devuelve el backend.
library;

import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

import '../camara/conversor_jpeg.dart';
import '../camara/rotacion.dart';
import '../config/ajustes_conexion.dart';
import '../procesamiento/esqueleto_remoto.dart';
import '../red/cliente_stream.dart';
import '../red/cola_fotograma.dart';
import '../red/protocolo.dart';
import '../tema/paleta.dart';
import '../visualizacion/catalogo_metricas.dart';
import '../visualizacion/graficos.dart';
import '../visualizacion/pintor_angulos.dart';
import '../visualizacion/registro_sesion.dart';
import '../visualizacion/vista_camara.dart';
import 'pantalla_guia_metricas.dart';
import 'pantalla_resultados.dart';

class PantallaSesionRemota extends StatefulWidget {
  final AjustesConexion ajustes;
  final String ejercicio;

  /// Vista de la cámara elegida ('lateral' o 'frontal').
  final String vista;

  const PantallaSesionRemota({super.key, required this.ajustes, required this.ejercicio, required this.vista});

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
  final RegistroSesion _registro = RegistroSesion();
  final MonitorVista _vista = MonitorVista();
  ResultadoPose? _ultimoRegistrado;
  bool _finalizando = false;

  /// El panel de medidores se puede ocultar para ver la cámara completa.
  bool _panelVisible = true;

  String get _nombreEjercicio => nombreConVista(widget.ejercicio, widget.vista);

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
      vista: widget.vista,
      camara: _direccion == CameraLensDirection.front ? 'front' : 'back',
    );
    cliente.addListener(() {
      _registrar(cliente.ultimoResultado);
      if (mounted) setState(() {});
    });
    cliente.alQuedarLibre = _enviarEnEspera;
    _cliente = cliente;
    await cliente.conectar();
    await _abrirCamara();
  }

  /// Guarda cada resultado nuevo para las gráficas de la sesión.
  void _registrar(ResultadoPose? r) {
    if (r == null || identical(r, _ultimoRegistrado)) return;
    _ultimoRegistrado = r;
    _registro.agregar(tsMs: r.ts, detectado: r.detectado, metricas: r.metricas, fase: r.fase);
    if (r.detectado) _vista.agregar(r.ts / 1000.0, relacionVista(r.puntos, r.anchoImagen, r.altoImagen));
  }

  Future<void> _abrirCamara() async {
    try {
      _camaras = await availableCameras();
      final elegida = _camaras.firstWhere((c) => c.lensDirection == _direccion, orElse: () => _camaras.first);
      final controlador = CameraController(
        elegida,
        widget.ajustes.presetResolucion,
        enableAudio: false,
        imageFormatGroup: Platform.isIOS ? ImageFormatGroup.bgra8888 : ImageFormatGroup.nv21,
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
      final jpeg = await ConversorJpeg.convertir(imagen, calidad: widget.ajustes.calidadJpegEfectiva);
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
    if (_finalizando) return;
    setState(() => _finalizando = true);
    final resumen = await _cliente?.detener();
    await _liberarCamara();
    if (!mounted) return;
    await Navigator.of(context).pushReplacement(MaterialPageRoute(
      builder: (_) => PantallaResultados(
        ejercicio: widget.ejercicio,
        vista: widget.vista,
        nombreEjercicio: _nombreEjercicio,
        resumen: resumen,
        registro: _registro,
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
          IconButton(
            tooltip: 'Cómo leer el análisis',
            icon: const Icon(Icons.help_outline),
            onPressed: () => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => PantallaGuiaMetricas(ejercicioInicial: widget.ejercicio, vistaInicial: widget.vista))),
          ),
          if (_camaras.length > 1)
            IconButton(tooltip: 'Cambiar cámara', icon: const Icon(Icons.cameraswitch), onPressed: _cambiarCamara),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: colorError,
                foregroundColor: Colors.white,
                minimumSize: const Size(0, 38),
                padding: const EdgeInsets.symmetric(horizontal: 12),
              ),
              onPressed: _finalizando ? null : _finalizar,
              icon: const Icon(Icons.stop, size: 18),
              label: const Text('Finalizar'),
            ),
          ),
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
        if (r != null)
          Material(
            color: superficieOscura,
            child: InkWell(
              onTap: () => setState(() => _panelVisible = !_panelVisible),
              child: SizedBox(
                height: 22,
                width: double.infinity,
                child: Icon(_panelVisible ? Icons.expand_more : Icons.expand_less,
                    size: 20,
                    color: textoSecundario,
                    semanticLabel: _panelVisible ? 'Ocultar medidores' : 'Mostrar medidores'),
              ),
            ),
          ),
        if (r != null && !_panelVisible)
          Container(color: superficieOscura, height: MediaQuery.paddingOf(context).bottom),
        if (r != null && _panelVisible)
          PanelEnVivo(
              ejercicio: widget.ejercicio,
              vistaElegida: widget.vista,
              resultado: r,
              registro: _registro,
              estadoConteo: cliente?.estadoConteo ?? '',
              esperaConteoS: cliente?.esperaConteoS ?? 0,
              vista: _vista),
      ]),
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
        Text(
            '${c.fpsEfectivo.toStringAsFixed(1)} fps · ${c.latenciaMs.toStringAsFixed(0)} ms'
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
        if (r != null && r.detectado)
          CustomPaint(
            painter: PintorAngulos(
              ejercicio: widget.ejercicio,
              vista: widget.vista,
              puntos: r.puntos,
              metricas: r.metricas,
              espejar: c.description.lensDirection == CameraLensDirection.front,
            ),
          ),
      ]),
    );
  }
}

/// Panel en vivo: estado de la repetición, medidores de cada variable con el
/// rango recorrido en la sesión y gráfica de los últimos segundos de la señal
/// del contador.
class PanelEnVivo extends StatelessWidget {
  final String ejercicio;

  /// Vista de la cámara elegida ('lateral' o 'frontal'); null = predeterminada.
  final String? vistaElegida;
  final ResultadoPose resultado;
  final RegistroSesion registro;

  /// desactivado | experimental | validado, según el servidor.
  final String estadoConteo;

  /// Espera inicial del contador (s), según el servidor.
  final double esperaConteoS;

  /// Comprobación provisional de vista lateral (solo aviso).
  final MonitorVista? vista;

  const PanelEnVivo(
      {super.key,
      required this.ejercicio,
      this.vistaElegida,
      required this.resultado,
      required this.registro,
      this.estadoConteo = '',
      this.esperaConteoS = 0,
      this.vista});

  @override
  Widget build(BuildContext context) {
    final r = resultado;
    final metricas = metricasDe(ejercicio, vistaElegida);
    final aviso = vista == null ? null : avisoVista(ejercicio, vistaDe(ejercicio, vistaElegida), vista!);
    final medidores = metricas.where((m) => m.tipo != TipoMetrica.bipolar).toList();
    final bipolares = metricas.where((m) => m.tipo == TipoMetrica.bipolar).toList();
    final senal = metricas.isEmpty ? null : metricas.first;
    return Container(
      width: double.infinity,
      color: superficieOscura,
      padding: EdgeInsets.fromLTRB(12, 0, 12, 8 + MediaQuery.paddingOf(context).bottom),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          Expanded(
            child: Text(r.conteoActivo ? 'Repeticiones: ${r.repeticiones}' : 'Conteo sin calibrar',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: r.conteoActivo ? textoPrincipal : colorAdvertencia)),
          ),
          const SizedBox(width: 8),
          Flexible(child: _chip('Fase: ${nombresFase[r.fase] ?? r.fase}', turquesa)),
        ]),
        if (r.conteoActivo && estadoConteo == 'experimental')
          const Padding(
            padding: EdgeInsets.only(top: 2),
            child: Text('Conteo experimental (umbrales no validados)',
                style: TextStyle(fontSize: 11.5, color: colorAdvertencia)),
          ),
        if (r.conteoActivo && r.estadoRepeticion == 'esperando')
          _aviso(Icons.hourglass_top, textoEspera(ejercicio, esperaConteoS), turquesa)
        else if (r.conteoActivo) ...[
          const SizedBox(height: 6),
          _estadosRepeticion(r.estadoRepeticion),
        ],
        if (aviso != null) _aviso(Icons.screen_rotation_alt, aviso, colorAdvertencia),
        const SizedBox(height: 6),
        if (!r.detectado)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 4),
            child: Text('No se detecta a la persona', style: TextStyle(color: colorAdvertencia)),
          ),
        LayoutBuilder(builder: (context, c) {
          final n = medidores.length.clamp(1, 4);
          final ancho = ((c.maxWidth - (n - 1) * 8) / n).clamp(60.0, 120.0);
          return Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
            for (final m in medidores.take(4))
              MedidorAngular(info: m, valor: r.metricas[m.clave], rango: registro.rango(m.clave), ancho: ancho),
          ]);
        }),
        for (final m in bipolares) ...[
          const SizedBox(height: 6),
          EscalaBipolar(info: m, valor: r.metricas[m.clave], rango: registro.rango(m.clave), compacta: true),
        ],
        if (senal != null) ...[
          const SizedBox(height: 6),
          Text('${senal.nombre} · últimos 10 s', style: const TextStyle(fontSize: 11, color: textoSecundario)),
          const SizedBox(height: 2),
          GraficaSerie(
              info: senal, serie: registro.serie(senal.clave, desdeT: registro.duracionS - 10), alto: 64, ventanaS: 10),
        ],
        ...r.retroalimentacion.map((m) => Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('• $m', style: const TextStyle(color: colorAdvertencia, fontSize: 12.5)),
            )),
      ]),
    );
  }

  Widget _aviso(IconData icono, String texto, Color color) => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icono, size: 16, color: color),
          const SizedBox(width: 6),
          Expanded(child: Text(texto, style: TextStyle(fontSize: 12.5, color: color))),
        ]),
      );

  Widget _chip(String texto, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color.withValues(alpha: 0.6)),
        ),
        child: Text(texto,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600)),
      );

  /// Máquina de estados del contador (reposo → en movimiento → zona crítica →
  /// bloqueo final) con el estado actual resaltado.
  Widget _estadosRepeticion(String actual) => Row(children: [
        for (final (i, (id, nombre)) in estadosRepeticion.indexed) ...[
          if (i > 0) const Icon(Icons.chevron_right, size: 14, color: textoSecundario),
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 4),
              decoration: BoxDecoration(
                color: id == actual ? acentoInterfaz : fondoOscuro,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(nombre,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: id == actual ? const Color(0xFF07131D) : textoSecundario)),
            ),
          ),
        ],
      ]);
}
