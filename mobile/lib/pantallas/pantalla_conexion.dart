/// Pantalla inicial: conexión con el servidor de la laptop, selección del
/// ejercicio y acceso al modo local (ML Kit, sin servidor).
library;

import 'package:flutter/material.dart';

import '../config/ajustes_conexion.dart';
import '../red/cliente_api.dart';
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

class _PantallaConexionState extends State<PantallaConexion> {
  AjustesConexion? _ajustes;
  final _controladorHost = TextEditingController();
  final _controladorPuerto = TextEditingController();
  String _ejercicio = 'squat';
  String _estado = 'Sin comprobar';
  bool _servidorListo = false;
  bool _ocupado = false;

  @override
  void initState() {
    super.initState();
    AjustesConexion.cargar().then((a) {
      setState(() {
        _ajustes = a;
        _controladorHost.text = a.host;
        _controladorPuerto.text = '${a.puerto}';
      });
    });
  }

  @override
  void dispose() {
    _controladorHost.dispose();
    _controladorPuerto.dispose();
    super.dispose();
  }

  void _leerCampos() {
    final a = _ajustes!;
    a.host = _controladorHost.text.trim();
    a.puerto = int.tryParse(_controladorPuerto.text.trim()) ?? 8000;
  }

  Future<void> _buscar() async {
    setState(() {
      _ocupado = true;
      _estado = 'Buscando servidor en la red Wi-Fi...';
    });
    try {
      final s = await buscarServidor();
      if (s == null) {
        _estado =
            'No se encontró automáticamente. Escriba la IP que muestra la laptop.';
      } else {
        _controladorHost.text = s.host;
        _controladorPuerto.text = '${s.puerto}';
        _estado = 'Encontrado: ${s.nombre} (${s.host})';
        await _probar();
      }
    } catch (e) {
      _estado = 'Error al buscar: $e';
    }
    if (mounted) setState(() => _ocupado = false);
  }

  Future<void> _probar() async {
    _leerCampos();
    final a = _ajustes!;
    if (a.host.isEmpty) {
      setState(() => _estado = 'Escriba la IP de la laptop');
      return;
    }
    setState(() {
      _ocupado = true;
      _estado = 'Conectando con ${a.host}:${a.puerto}...';
    });
    try {
      final salud = await consultarEstado(a.urlBase, token: a.token);
      final modelo = salud['model'] as Map<String, dynamic>? ?? {};
      _servidorListo = modelo['ready'] == true;
      _estado = _servidorListo
          ? 'Conectado. Motor: ${salud['pose_backend']} (${modelo['detail']})'
          : 'Servidor conectado, pero el modelo no está listo: ${modelo['detail']}';
      await a.guardar();
    } catch (e) {
      _servidorListo = false;
      _estado =
          'Sin respuesta de ${a.host}:${a.puerto}. Revise que la laptop y el teléfono '
          'estén en la misma Wi-Fi y que el firewall permita el puerto. ($e)';
    }
    if (mounted) setState(() => _ocupado = false);
  }

  Future<void> _iniciar() async {
    _leerCampos();
    await _ajustes!.guardar();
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
            tooltip: 'Ajustes de captura',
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
                _encabezadoSeccion(
                  'Conexión',
                  'Configura el servidor que procesa las sesiones.',
                ),
                const SizedBox(height: 14),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Row(
                          children: [
                            Icon(Icons.laptop_mac, color: acentoInterfaz),
                            SizedBox(width: 9),
                            Text(
                              'Servidor de procesamiento',
                              style: TextStyle(
                                  fontSize: 16, fontWeight: FontWeight.w700),
                            ),
                          ],
                        ),
                        const SizedBox(height: 18),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _controladorHost,
                                keyboardType: TextInputType.url,
                                decoration: const InputDecoration(
                                  labelText: 'IP de la laptop',
                                  hintText: '192.168.1.20',
                                  prefixIcon: Icon(Icons.computer),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            // Ancho fijo: con Expanded el campo quedaba
                            // demasiado estrecho y el puerto se cortaba.
                            SizedBox(
                              width: 104,
                              child: TextField(
                                controller: _controladorPuerto,
                                keyboardType: TextInputType.number,
                                maxLength: 5,
                                decoration: const InputDecoration(
                                  labelText: 'Puerto',
                                  counterText: '',
                                  contentPadding: EdgeInsets.symmetric(
                                      horizontal: 12, vertical: 16),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        Wrap(
                          spacing: 10,
                          runSpacing: 8,
                          children: [
                            OutlinedButton.icon(
                              onPressed: _ocupado ? null : _buscar,
                              icon: const Icon(Icons.wifi_find, size: 19),
                              label: const Text('Buscar servidor'),
                            ),
                            OutlinedButton.icon(
                              onPressed: _ocupado ? null : _probar,
                              icon: const Icon(Icons.network_check, size: 19),
                              label: const Text('Probar conexión'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: fondoOscuro,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                _servidorListo
                                    ? Icons.check_circle
                                    : Icons.info_outline,
                                color: _servidorListo
                                    ? acentoInterfaz
                                    : textoSecundario,
                                size: 19,
                              ),
                              const SizedBox(width: 9),
                              Expanded(
                                child: Text(
                                  _estado,
                                  style: const TextStyle(
                                    color: textoSecundario,
                                    height: 1.35,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                              if (_ocupado) ...[
                                const SizedBox(width: 8),
                                const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child:
                                      CircularProgressIndicator(strokeWidth: 2),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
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
                TextField(
                    controller: token,
                    decoration: const InputDecoration(
                        labelText: 'Token del servidor (opcional)')),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: () async {
                    a.token = token.text.trim();
                    await a.guardar();
                    if (ctx.mounted) Navigator.of(ctx).pop();
                  },
                  child: const Text('Guardar'),
                ),
              ]),
        ),
      ),
    );
    token.dispose();
  }
}
