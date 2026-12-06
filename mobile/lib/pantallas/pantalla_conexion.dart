/// Pantalla inicial: conexión automática con el servidor, selección del
/// ejercicio y acceso al modo local (ML Kit, sin servidor).
library;

import 'dart:async';

import 'package:flutter/material.dart';

import '../config/ajustes_conexion.dart';
import '../red/conexion_automatica.dart';
import '../red/protocolo.dart';
import '../tema/paleta.dart';
import 'pantalla_guia_metricas.dart';
import 'pantalla_historial.dart';
import 'pantalla_modo_local.dart';
import 'pantalla_sesion_remota.dart';

class PantallaConexion extends StatefulWidget {
  const PantallaConexion({super.key});

  @override
  State<PantallaConexion> createState() => _PantallaConexionState();
}

class _PantallaConexionState extends State<PantallaConexion> with WidgetsBindingObserver {
  AjustesConexion? _ajustes;
  final _conector = ConectorAutomatico();
  String _ejercicio = 'squat';
  String _estado = 'Conectando con el sistema...';
  bool _servidorListo = false;
  bool _ocupado = false;
  bool _sinRespuesta = false;
  Timer? _reintento;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    AjustesConexion.cargar().then((a) {
      if (!mounted) return;
      setState(() => _ajustes = a);
      _conectar();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _reintento?.cancel();
    super.dispose();
  }

  /// Al volver a la app (p. ej., tras cambiar de Wi-Fi) se comprueba de nuevo.
  @override
  void didChangeAppLifecycleState(AppLifecycleState estado) {
    if (estado == AppLifecycleState.resumed && _ajustes != null) _conectar();
  }

  /// Conexión automática: último servidor, descubrimiento y barrido de la red.
  /// Si no lo encuentra, vuelve a intentarlo cada pocos segundos.
  Future<void> _conectar() async {
    final a = _ajustes;
    if (a == null || _ocupado) return;
    _reintento?.cancel();
    setState(() {
      _ocupado = true;
      _sinRespuesta = false;
    });
    ServidorConectado? s;
    try {
      s = await _conector.conectar(
        ultimoHost: a.host,
        ultimoPuerto: a.puerto,
        alAvanzar: (t) {
          if (mounted) setState(() => _estado = t);
        },
      );
    } catch (_) {
      s = null;
    }
    if (!mounted) return;
    if (s != null) {
      a.host = s.host;
      a.puerto = s.puerto;
      await a.guardar();
      _servidorListo = s.modeloListo;
      _estado = _servidorListo
          ? 'Conectado al sistema'
          : 'Conectado, pero el sistema todavía se está preparando...';
      if (!_servidorListo) {
        _reintento = Timer(const Duration(seconds: 5), _conectar);
      }
    } else {
      _servidorListo = false;
      _sinRespuesta = true;
      _estado = 'No se encuentra el sistema. Comprueba que el teléfono esté en la '
          'misma red Wi-Fi que el equipo del sistema y que este esté encendido. '
          'Se volverá a intentar automáticamente.';
      _reintento = Timer(const Duration(seconds: 8), _conectar);
    }
    setState(() => _ocupado = false);
  }

  Future<void> _iniciar() async {
    if (!mounted) return;
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) =>
          PantallaSesionRemota(ajustes: _ajustes!, ejercicio: _ejercicio),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final a = _ajustes;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 20,
        title: const Row(
          children: [
            Icon(Icons.fitness_center, color: acentoInterfaz, size: 25),
            SizedBox(width: 10),
            Text('Powerlifting AI'),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Ajustes',
            icon: const Icon(Icons.tune),
            onPressed: a == null ? null : () => _mostrarAjustes(context, a),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: a == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              // Margen inferior con la barra de navegación de Android
              // (edge-to-edge): evita que tape el último botón.
              padding: EdgeInsets.fromLTRB(
                  16, 8, 16, 28 + MediaQuery.paddingOf(context).bottom),
              children: [
                _tarjetaEstado(),
                const SizedBox(height: 26),
                _encabezadoSeccion(
                  'Ejercicio',
                  'Selecciona el movimiento que deseas analizar.',
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 9,
                  runSpacing: 9,
                  children: ejerciciosDisponibles.entries.map((e) {
                    final seleccionado = _ejercicio == e.key;
                    return ChoiceChip(
                      avatar: Icon(
                        seleccionado
                            ? Icons.check_circle
                            : Icons.fitness_center,
                        size: 18,
                        color: seleccionado
                            ? const Color(0xFF07131D)
                            : textoSecundario,
                      ),
                      label: Text(e.value),
                      selected: seleccionado,
                      onSelected: (_) => setState(() => _ejercicio = e.key),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 8),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 24),
                FilledButton.icon(
                  onPressed: _servidorListo && !_ocupado ? _iniciar : null,
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: const Text('Iniciar sesión con servidor'),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _servidorListo && !_ocupado
                      ? () => Navigator.of(context).push(MaterialPageRoute(
                          builder: (_) => PantallaHistorial(ajustes: _ajustes!)))
                      : null,
                  icon: const Icon(Icons.history),
                  label: const Text('Historial de sesiones'),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(
                        builder: (_) => const PantallaModoLocal()),
                  ),
                  icon: const Icon(Icons.center_focus_strong),
                  label: const Text('Abrir vista previa de pose'),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(
                        builder: (_) =>
                            PantallaGuiaMetricas(ejercicioInicial: _ejercicio)),
                  ),
                  icon: const Icon(Icons.help_outline),
                  label: const Text('Cómo leer el análisis'),
                ),
                const SizedBox(height: 8),
                const Text(
                  'La vista previa local permite comprobar el encuadre y la detección. '
                  'La evaluación técnica se realiza mediante una sesión con el servidor.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      color: textoSecundario, fontSize: 12, height: 1.4),
                ),
              ],
            ),
    );
  }

  Widget _tarjetaEstado() {
    final color = _servidorListo ? acentoInterfaz : (_sinRespuesta ? colorAdvertencia : textoSecundario);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            if (_ocupado)
              const SizedBox(
                  width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4))
            else
              Icon(
                _servidorListo ? Icons.check_circle : (_sinRespuesta ? Icons.wifi_off : Icons.sync),
                color: color,
                size: 24,
              ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                _estado,
                style: TextStyle(
                  color: _servidorListo ? null : textoSecundario,
                  fontWeight: _servidorListo ? FontWeight.w700 : FontWeight.w400,
                  fontSize: _servidorListo ? 15 : 13,
                  height: 1.35,
                ),
              ),
            ),
            if (_sinRespuesta && !_ocupado)
              TextButton(onPressed: _conectar, child: const Text('Reintentar')),
          ],
        ),
      ),
    );
  }

  Widget _encabezadoSeccion(String titulo, String subtitulo) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(titulo,
            style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        Text(subtitulo,
            style: const TextStyle(color: textoSecundario, fontSize: 13)),
      ],
    );
  }

  Future<void> _mostrarAjustes(BuildContext context, AjustesConexion a) async {
    final token = TextEditingController(text: a.token);
    final host = TextEditingController(text: a.host);
    final puerto = TextEditingController(text: '${a.puerto}');
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => Padding(
          padding: EdgeInsets.fromLTRB(
              16, 16, 16, MediaQuery.of(ctx).viewInsets.bottom + 16),
          child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Ajustes de captura',
                    style:
                        TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: a.resolucion,
                  decoration: const InputDecoration(labelText: 'Resolución'),
                  items: const [
                    DropdownMenuItem(
                        value: 'low',
                        child: Text('Baja (~320x240, menos datos)')),
                    DropdownMenuItem(
                        value: 'medium',
                        child: Text('Media (~720x480, recomendado)')),
                  ],
                  onChanged: (v) =>
                      setLocal(() => a.resolucion = v ?? 'medium'),
                ),
                Text('Calidad JPEG: ${a.calidadJpeg}'),
                Slider(
                    min: 30,
                    max: 95,
                    divisions: 13,
                    value: a.calidadJpeg.toDouble(),
                    onChanged: (v) =>
                        setLocal(() => a.calidadJpeg = v.round())),
                Text('Fotogramas por segundo máximos: ${a.fpsMaximo}'),
                Slider(
                    min: 5,
                    max: 30,
                    divisions: 5,
                    value: a.fpsMaximo.toDouble(),
                    onChanged: (v) => setLocal(() => a.fpsMaximo = v.round())),
                DropdownButtonFormField<int>(
                  initialValue: a.correccionRotacion,
                  decoration: const InputDecoration(
                      labelText:
                          'Corrección de rotación (si el esqueleto sale girado)'),
                  items: const [0, 90, 180, 270]
                      .map(
                          (g) => DropdownMenuItem(value: g, child: Text('$g°')))
                      .toList(),
                  onChanged: (v) =>
                      setLocal(() => a.correccionRotacion = v ?? 0),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Grabar puntos clave de la sesión'),
                  subtitle: const Text(
                      'Solo con consentimiento del participante. Guarda landmarks, '
                      'no imágenes. Requiere RECORD_LANDMARKS=true en el servidor.'),
                  value: a.grabarLandmarks,
                  onChanged: (v) => setLocal(() => a.grabarLandmarks = v),
                ),
                const SizedBox(height: 4),
                const Text('Soporte técnico (normalmente no hace falta)',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: textoSecundario)),
                Row(children: [
                  Expanded(
                    child: TextField(
                        controller: host,
                        keyboardType: TextInputType.url,
                        decoration: const InputDecoration(labelText: 'Dirección del servidor')),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 96,
                    child: TextField(
                        controller: puerto,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Puerto')),
                  ),
                ]),
                TextField(
                    controller: token,
                    decoration: const InputDecoration(
                        labelText: 'Token del servidor (opcional)')),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: () async {
                    a.token = token.text.trim();
                    a.host = host.text.trim();
                    a.puerto = int.tryParse(puerto.text.trim()) ?? 8000;
                    await a.guardar();
                    if (ctx.mounted) Navigator.of(ctx).pop();
                    _servidorListo = false;
                    _conectar();
                  },
                  child: const Text('Guardar'),
                ),
              ]),
        ),
      ),
    );
    token.dispose();
    host.dispose();
    puerto.dispose();
  }
}
