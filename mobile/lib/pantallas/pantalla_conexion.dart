/// Pantalla inicial: conexión automática con el servidor de la laptop,
/// selección del ejercicio y acceso al modo local (ML Kit, sin servidor).
///
/// La persona no escribe ninguna dirección: la app se conecta sola y vuelve a
/// buscar el servidor si deja de responder (p. ej., si la laptop cambió de IP).
/// La dirección manual queda en Ajustes solo para redes que bloquean la búsqueda.
library;

import 'dart:async';

import 'package:flutter/material.dart';

import '../config/ajustes_conexion.dart';
import '../red/cliente_api.dart';
import '../red/conexion_automatica.dart';
import '../red/protocolo.dart';
import '../tema/paleta.dart';
import 'pantalla_acceso.dart';
import 'pantalla_guia_metricas.dart';
import 'pantalla_historial.dart';
import 'pantalla_modo_local.dart';
import 'pantalla_perfil.dart';
import 'pantalla_sesion_remota.dart';

class PantallaConexion extends StatefulWidget {
  const PantallaConexion({super.key});

  @override
  State<PantallaConexion> createState() => _PantallaConexionState();
}

class _PantallaConexionState extends State<PantallaConexion> with WidgetsBindingObserver {
  AjustesConexion? _ajustes;
  String _ejercicio = 'squat';
  ResultadoConexion? _conexion;
  bool _ocupado = false;
  Timer? _vigilante;

  bool get _servidorListo => _conexion?.listo == true;

  late final ConectorAutomatico _conector = ConectorAutomatico(
    probar: (host, puerto) =>
        consultarEstado(Uri(scheme: 'http', host: host, port: puerto), token: _ajustes?.token ?? ''),
    buscar: buscarServidor,
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    AjustesConexion.cargar().then((a) {
      if (!mounted) return;
      setState(() => _ajustes = a);
      _conectar();
      // Revisión periódica: si el servidor deja de responder (o la laptop
      // cambia de IP) se vuelve a buscar sin que la persona haga nada.
      _vigilante = Timer.periodic(const Duration(seconds: 8), (_) => _revisar());
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _vigilante?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _revisar();
  }

  /// Conecta con la última dirección que funcionó o busca el servidor.
  Future<void> _conectar() async {
    final a = _ajustes;
    if (a == null || _ocupado) return;
    setState(() => _ocupado = true);
    final r = await _conector.conectar(hostGuardado: a.host, puertoGuardado: a.puerto);
    if (r.host.isNotEmpty && (r.host != a.host || r.puerto != a.puerto)) {
      a.host = r.host;
      a.puerto = r.puerto;
      await a.guardar();
    }
    if (mounted) {
      setState(() {
        _conexion = r;
        _ocupado = false;
      });
    }
    if (r.listo) await _verificarDeportista();
  }

  /// Comprueba que la sesión guardada del deportista sigue siendo válida.
  Future<void> _verificarDeportista() async {
    final a = _ajustes;
    if (a == null || !a.sesionIniciada) return;
    try {
      final p = await miPerfil(a.urlBase, a.tokenDeportista);
      if (p.nombre != a.nombreDeportista) await a.guardarDeportista(a.tokenDeportista, p.usuario, p.nombre);
    } on ErrorCuenta catch (e) {
      if (e.sesionVencida) await a.guardarDeportista('', a.usuarioDeportista, '');
    }
    if (mounted) setState(() {});
  }

  Future<void> _abrirAcceso() async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => PantallaAcceso(ajustes: _ajustes!)));
    if (mounted) setState(() {});
  }

  Future<void> _abrirPerfil() async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => PantallaPerfil(ajustes: _ajustes!)));
    if (mounted) setState(() {});
  }

  Widget _tarjetaDeportista(AjustesConexion a) {
    final dentro = a.sesionIniciada;
    return Card(
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        leading: CircleAvatar(
          backgroundColor: superficieElevada,
          child: Icon(dentro ? Icons.person : Icons.person_outline,
              color: dentro ? acentoInterfaz : textoSecundario),
        ),
        title: Text(dentro ? a.nombreDeportista : 'Sin sesión iniciada',
            style: const TextStyle(fontWeight: FontWeight.w700)),
        subtitle: Text(
          dentro
              ? '@${a.usuarioDeportista} · tus sesiones se guardan a tu nombre'
              : 'Inicia sesión o crea tu cuenta para analizar y guardar tus sesiones',
          style: const TextStyle(color: textoSecundario, fontSize: 12.5),
        ),
        trailing: Icon(dentro ? Icons.chevron_right : Icons.login, color: textoSecundario),
        onTap: !_servidorListo ? null : (dentro ? _abrirPerfil : _abrirAcceso),
      ),
    );
  }

  /// Comprueba la conexión solo si esta pantalla está visible.
  Future<void> _revisar() async {
    final a = _ajustes;
    if (a == null || _ocupado || !mounted || ModalRoute.of(context)?.isCurrent != true) return;
    if (_servidorListo && await _conector.sigueConectado(a.host, a.puerto)) return;
    if (mounted) await _conectar();
  }

  Future<void> _iniciar() async {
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
                  'La app se conecta sola al equipo que analiza tus sesiones.',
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
                              'Equipo de análisis',
                              style: TextStyle(
                                  fontSize: 16, fontWeight: FontWeight.w700),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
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
                                  textoEstadoServidor(_ocupado && _conexion == null ? null : _conexion),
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
                  'Deportista',
                  'Cada análisis queda registrado en tu cuenta.',
                ),
                const SizedBox(height: 12),
                _tarjetaDeportista(a),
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
                  onPressed: _servidorListo && !_ocupado
                      ? (a.sesionIniciada ? _iniciar : _abrirAcceso)
                      : null,
                  icon: Icon(a.sesionIniciada ? Icons.play_arrow_rounded : Icons.login),
                  label: Text(a.sesionIniciada ? 'Iniciar análisis' : 'Inicia sesión para analizar'),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _servidorListo && !_ocupado
                      ? () => Navigator.of(context).push(MaterialPageRoute(
                          builder: (_) => PantallaHistorial(ajustes: _ajustes!)))
                      : null,
                  icon: const Icon(Icons.history),
                  label: Text(a.sesionIniciada ? 'Mis sesiones' : 'Historial de sesiones'),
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
                TextField(
                    controller: token,
                    decoration: const InputDecoration(
                        labelText: 'Token del servidor (opcional)')),
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: const Text('Avanzado: dirección manual del servidor'),
                  subtitle: const Text(
                      'Solo si la app no se conecta sola (redes que bloquean la búsqueda).'),
                  children: [
                    Row(children: [
                      Expanded(
                        child: TextField(
                          controller: host,
                          keyboardType: TextInputType.url,
                          decoration: const InputDecoration(labelText: 'IP de la laptop'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      SizedBox(
                        width: 104,
                        child: TextField(
                          controller: puerto,
                          keyboardType: TextInputType.number,
                          maxLength: 5,
                          decoration: const InputDecoration(labelText: 'Puerto', counterText: ''),
                        ),
                      ),
                    ]),
                  ],
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: () async {
                    a.token = token.text.trim();
                    a.host = host.text.trim();
                    a.puerto = int.tryParse(puerto.text.trim()) ?? 8000;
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
    host.dispose();
    puerto.dispose();
    _conexion = null;
    await _conectar();
  }
}
