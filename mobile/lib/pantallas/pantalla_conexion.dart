/// Pantalla inicial: conexión con el servidor de la laptop, selección del
/// ejercicio y acceso al modo local (ML Kit, sin servidor).
library;

import 'package:flutter/material.dart';

import '../config/ajustes_conexion.dart';
import '../red/cliente_api.dart';
import '../red/protocolo.dart';
import '../tema/paleta.dart';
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
        _estado = 'No se encontró automáticamente. Escriba la IP que muestra la laptop.';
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
      _estado = 'Sin respuesta de ${a.host}:${a.puerto}. Revise que la laptop y el teléfono '
          'estén en la misma Wi-Fi y que el firewall permita el puerto. ($e)';
    }
    if (mounted) setState(() => _ocupado = false);
  }

  Future<void> _iniciar() async {
    _leerCampos();
    await _ajustes!.guardar();
    if (!mounted) return;
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => PantallaSesionRemota(ajustes: _ajustes!, ejercicio: _ejercicio),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final a = _ajustes;
    return Scaffold(
      appBar: AppBar(
        flexibleSpace: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(colors: [azulProfundo, turquesaOscuro]),
          ),
        ),
        title: const Row(children: [
          Icon(Icons.fitness_center, color: Colors.white),
          SizedBox(width: 10),
          Text('Powerlifting AI', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        ]),
        actions: [
          IconButton(
            tooltip: 'Ajustes de captura',
            icon: const Icon(Icons.tune, color: Colors.white),
            onPressed: a == null ? null : () => _mostrarAjustes(context, a),
          ),
        ],
      ),
      body: a == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Text('Servidor (laptop)', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                      const SizedBox(height: 12),
                      Row(children: [
                        Expanded(
                          flex: 3,
                          child: TextField(
                            controller: _controladorHost,
                            keyboardType: TextInputType.url,
                            decoration: const InputDecoration(labelText: 'IP de la laptop', hintText: '192.168.1.20'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextField(
                            controller: _controladorPuerto,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(labelText: 'Puerto'),
                          ),
                        ),
                      ]),
                      const SizedBox(height: 12),
                      Row(children: [
                        OutlinedButton.icon(
                          onPressed: _ocupado ? null : _buscar,
                          icon: const Icon(Icons.wifi_find),
                          label: const Text('Buscar'),
                        ),
                        const SizedBox(width: 8),
                        OutlinedButton.icon(
                          onPressed: _ocupado ? null : _probar,
                          icon: const Icon(Icons.network_check),
                          label: const Text('Probar'),
                        ),
                      ]),
                      const SizedBox(height: 12),
                      Row(children: [
                        Icon(_servidorListo ? Icons.check_circle : Icons.info_outline,
                            color: _servidorListo ? turquesa : Colors.white54, size: 18),
                        const SizedBox(width: 8),
                        Expanded(child: Text(_estado, style: const TextStyle(color: Colors.white70))),
                      ]),
                    ]),
                  ),
                ),
                const SizedBox(height: 16),
                const Text('Ejercicio', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: ejerciciosDisponibles.entries
                      .map((e) => ChoiceChip(
                            label: Text(e.value),
                            selected: _ejercicio == e.key,
                            onSelected: (_) => setState(() => _ejercicio = e.key),
                          ))
                      .toList(),
                ),
                const SizedBox(height: 24),
                FilledButton.icon(
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                  onPressed: _servidorListo && !_ocupado ? _iniciar : null,
                  icon: const Icon(Icons.videocam),
                  label: const Text('Iniciar sesión con el servidor'),
                ),
                const SizedBox(height: 12),
                TextButton.icon(
                  onPressed: () => Navigator.of(context)
                      .push(MaterialPageRoute(builder: (_) => const PantallaModoLocal())),
                  icon: const Icon(Icons.phone_android),
                  label: const Text('Modo local sin servidor (ML Kit en el teléfono)'),
                ),
              ],
            ),
    );
  }

  Future<void> _mostrarAjustes(BuildContext context, AjustesConexion a) async {
    final token = TextEditingController(text: a.token);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => Padding(
          padding: EdgeInsets.fromLTRB(16, 16, 16, MediaQuery.of(ctx).viewInsets.bottom + 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Ajustes de captura', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              initialValue: a.resolucion,
              decoration: const InputDecoration(labelText: 'Resolución'),
              items: const [
                DropdownMenuItem(value: 'low', child: Text('Baja (~320x240, menos datos)')),
                DropdownMenuItem(value: 'medium', child: Text('Media (~720x480, recomendado)')),
              ],
              onChanged: (v) => setLocal(() => a.resolucion = v ?? 'medium'),
            ),
            Text('Calidad JPEG: ${a.calidadJpeg}'),
            Slider(min: 30, max: 95, divisions: 13, value: a.calidadJpeg.toDouble(),
                onChanged: (v) => setLocal(() => a.calidadJpeg = v.round())),
            Text('Fotogramas por segundo máximos: ${a.fpsMaximo}'),
            Slider(min: 5, max: 30, divisions: 5, value: a.fpsMaximo.toDouble(),
                onChanged: (v) => setLocal(() => a.fpsMaximo = v.round())),
            DropdownButtonFormField<int>(
              initialValue: a.correccionRotacion,
              decoration: const InputDecoration(labelText: 'Corrección de rotación (si el esqueleto sale girado)'),
              items: const [0, 90, 180, 270]
                  .map((g) => DropdownMenuItem(value: g, child: Text('$g°')))
                  .toList(),
              onChanged: (v) => setLocal(() => a.correccionRotacion = v ?? 0),
            ),
            TextField(controller: token, decoration: const InputDecoration(labelText: 'Token del servidor (opcional)')),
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
