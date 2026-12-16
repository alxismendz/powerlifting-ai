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
import '../cuenta/cliente_cuenta.dart';
import '../cuenta/sesion_cuenta.dart';
import '../red/cliente_api.dart';
import '../red/conexion_automatica.dart';
import '../red/protocolo.dart';
import '../tema/paleta.dart';
import 'pantalla_guia_metricas.dart';
import 'pantalla_historial.dart';
import 'pantalla_modo_local.dart';
import 'pantalla_progreso.dart';
import 'pantalla_sesion_remota.dart';
import 'pantallas_cuenta.dart';

class PantallaConexion extends StatefulWidget {
  const PantallaConexion({super.key});

  @override
  State<PantallaConexion> createState() => _PantallaConexionState();
}

class _PantallaConexionState extends State<PantallaConexion> with WidgetsBindingObserver {
  AjustesConexion? _ajustes;
  String _ejercicio = 'squat';

  /// Vista de la cámara elegida para cada ejercicio (empieza en la de siempre).
  final Map<String, String> _vistas = Map.of(vistaPredeterminada);
  String get _vista => vistaDe(_ejercicio, _vistas[_ejercicio]);
  ResultadoConexion? _conexion;
  bool _ocupado = false;
  Timer? _vigilante;
  final SesionCuenta _cuenta = SesionCuenta();

  /// El servidor exige cuenta de deportista (AUTH_MODE=users).
  bool _requiereCuenta = false;

  bool get _servidorListo => _conexion?.listo == true;

  /// Se arma en cada uso porque la dirección de internet puede cambiar en Ajustes.
  ConectorAutomatico get _conector => ConectorAutomatico(
        probar: (host, puerto) =>
            consultarEstado(Uri(scheme: 'http', host: host, port: puerto), token: _ajustes?.token ?? ''),
        buscar: buscarServidor,
        urlPublica: _ajustes?.uriPublica,
        probarUrl: (u) =>
            consultarEstado(u, token: _ajustes?.token ?? '', espera: const Duration(seconds: 10)),
      );

  ClienteCuenta get _clienteCuenta => ClienteCuenta(_ajustes!.urlBase);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _cuenta.cargar().catchError((_) {}).whenComplete(() {
      if (mounted) setState(() {});
    });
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
    final r = await _conector.conectar(hostGuardado: a.host, puertoGuardado: a.puerto, seguroGuardado: a.seguro);
    if (r.host.isNotEmpty && (r.host != a.host || r.puerto != a.puerto || r.seguro != a.seguro)) {
      a.host = r.host;
      a.puerto = r.puerto;
      a.seguro = r.seguro;
      await a.guardar();
    }
    var requiere = _requiereCuenta;
    if (r.host.isNotEmpty) {
      try {
        requiere = (await consultarInfo(a.urlBase))['auth_mode'] == 'users';
      } catch (_) {
        // Servidor anterior sin /info completo: se mantiene lo último conocido.
      }
    }
    if (mounted) {
      setState(() {
        _conexion = r;
        _requiereCuenta = requiere;
        _ocupado = false;
      });
    }
  }

  /// Deja listo el token del deportista; pide iniciar sesión si hace falta.
  Future<bool> _prepararCuenta() async {
    final a = _ajustes!;
    if (!_requiereCuenta) {
      a.tokenCuenta = '';
      return true;
    }
    var t = await _cuenta.tokenVigente(_clienteCuenta);
    if (t == null) {
      if (!mounted) return false;
      final ok = await _abrirAcceso();
      if (ok) t = await _cuenta.tokenVigente(_clienteCuenta);
    }
    a.tokenCuenta = t ?? '';
    if (mounted) setState(() {});
    return t != null;
  }

  Future<bool> _abrirAcceso({bool registro = false}) async {
    final ok = await Navigator.of(context).push<bool>(MaterialPageRoute(
      builder: (_) => registro
          ? PantallaRegistro(cliente: _clienteCuenta, sesion: _cuenta)
          : PantallaAcceso(cliente: _clienteCuenta, sesion: _cuenta),
    ));
    if (mounted) setState(() {});
    return ok == true;
  }

  /// Comprueba la conexión solo si esta pantalla está visible.
  Future<void> _revisar() async {
    final a = _ajustes;
    if (a == null || _ocupado || !mounted || ModalRoute.of(context)?.isCurrent != true) return;
    if (_servidorListo && await _conector.sigueConectado(a.host, a.puerto, seguro: a.seguro)) return;
    if (mounted) await _conectar();
  }

  Future<void> _iniciar() async {
    await _ajustes!.guardar();
    if (!await _prepararCuenta() || !mounted) return;
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) =>
          PantallaSesionRemota(ajustes: _ajustes!, ejercicio: _ejercicio, vista: _vista),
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
                if (_requiereCuenta && _servidorListo) ...[
                  const SizedBox(height: 14),
                  _tarjetaCuenta(),
                ],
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
                const SizedBox(height: 22),
                _encabezadoSeccion(
                  'Vista de la cámara',
                  'De perfil o de frente: cada vista mide ángulos distintos.',
                ),
                const SizedBox(height: 12),
                SegmentedButton<String>(
                  segments: [
                    for (final v in vistasDisponibles.entries)
                      ButtonSegment(
                        value: v.key,
                        label: Text(v.value),
                        icon: Icon(v.key == 'lateral' ? Icons.switch_left : Icons.person_outline),
                      ),
                  ],
                  selected: {_vista},
                  onSelectionChanged: (s) => setState(() => _vistas[_ejercicio] = s.first),
                ),
                const SizedBox(height: 6),
                Text(
                  _textoVista(_ejercicio, _vista),
                  style: const TextStyle(fontSize: 12.5, color: textoSecundario),
                ),
                const SizedBox(height: 24),
                FilledButton.icon(
                  onPressed: _servidorListo && !_ocupado ? _iniciar : null,
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: const Text('Iniciar análisis'),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _servidorListo && !_ocupado
                      ? () async {
                          if (!await _prepararCuenta() || !context.mounted) return;
                          Navigator.of(context).push(MaterialPageRoute(
                              builder: (_) => PantallaHistorial(ajustes: _ajustes!)));
                        }
                      : null,
                  icon: const Icon(Icons.history),
                  label: const Text('Historial de sesiones'),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _servidorListo && !_ocupado
                      ? () async {
                          if (!await _prepararCuenta() || !context.mounted) return;
                          Navigator.of(context).push(MaterialPageRoute(
                              builder: (_) => PantallaProgreso(ajustes: _ajustes!)));
                        }
                      : null,
                  icon: const Icon(Icons.trending_up),
                  label: const Text('Mi progreso'),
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
                            PantallaGuiaMetricas(ejercicioInicial: _ejercicio, vistaInicial: _vista)),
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

  Widget _tarjetaCuenta() {
    final iniciada = _cuenta.iniciada;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              const Icon(Icons.person_outline, color: acentoInterfaz),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  iniciada
                      ? 'Hola${_cuenta.nombre.isEmpty ? '' : ', ${_cuenta.nombre}'}'
                      : 'Tu cuenta',
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
              ),
            ]),
            const SizedBox(height: 8),
            Text(
              iniciada
                  ? 'Tus análisis se guardan en tu historial personal.'
                  : 'Para analizar tus levantamientos necesitas una cuenta. Tus datos se guardan protegidos.',
              style: const TextStyle(color: textoSecundario, fontSize: 13, height: 1.35),
            ),
            const SizedBox(height: 12),
            if (iniciada)
              OutlinedButton.icon(
                onPressed: () async {
                  await Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => PantallaMiCuenta(cliente: _clienteCuenta, sesion: _cuenta)));
                  if (mounted) setState(() {});
                },
                icon: const Icon(Icons.manage_accounts_outlined),
                label: const Text('Mi cuenta'),
              )
            else
              Row(children: [
                Expanded(
                  child: FilledButton(onPressed: () => _abrirAcceso(), child: const Text('Iniciar sesión')),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton(
                      onPressed: () => _abrirAcceso(registro: true), child: const Text('Crear cuenta')),
                ),
              ]),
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
    final publica = TextEditingController(text: a.urlPublica);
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
                    const SizedBox(height: 10),
                    TextField(
                      controller: publica,
                      keyboardType: TextInputType.url,
                      decoration: const InputDecoration(
                          labelText: 'Dirección de internet del servidor',
                          hintText: 'https://…ts.net'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: () async {
                    a.token = token.text.trim();
                    a.host = host.text.trim();
                    a.puerto = int.tryParse(puerto.text.trim()) ?? 8000;
                    a.seguro = false;
                    a.urlPublica = publica.text.trim();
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
    publica.dispose();
    _conexion = null;
    await _conectar();
  }
}

/// Qué mide cada vista, para mostrarlo bajo el selector.
String _textoVista(String ejercicio, String vista) {
  final predeterminada = vista == vistaPredeterminada[ejercicio];
  final texto = switch ((ejercicio, vista)) {
    ('squat', 'lateral') => 'Rodilla, cadera, tronco y profundidad. Reglas en borrador.',
    ('deadlift', 'lateral') => 'Cadera, rodilla, tronco, hombros y espalda. Reglas en borrador.',
    ('bench_press', 'frontal') => 'Ambos codos, simetría y profundidad. Reglas en borrador.',
    ('squat', 'frontal') || ('deadlift', 'frontal') =>
      'Rodillas hacia dentro, nivel de hombros${ejercicio == 'deadlift' ? ', barra' : ''} y cadera. '
          'Experimental: solo mide, todavía no juzga.',
    ('bench_press', 'lateral') =>
      'Codo y antebrazo del lado de la cámara y trayectoria de la barra. Experimental.',
    _ => '',
  };
  return predeterminada ? texto : 'Nueva. $texto';
}

