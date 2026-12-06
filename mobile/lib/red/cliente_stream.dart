/// Cliente WebSocket para enviar fotogramas y recibir resultados.
///
/// Garantías de estabilidad de la conexión:
/// * Control de flujo: un solo fotograma "en vuelo"; el siguiente se envía al
///   llegar la respuesta (ya convertido de antemano, ver `cola_fotograma.dart`). La latencia no se acumula si la red o la laptop se
///   vuelven lentas (se procesan menos fotogramas por segundo).
/// * Vigilancia: si una respuesta tarda más de [tiempoMaximoRespuesta], el
///   fotograma se da por perdido y se continúa.
/// * Keep-alive: ping del WebSocket cada 5 s para detectar conexiones muertas.
/// * Reconexión automática con espera creciente (1, 2, 4, 8 s) si la
///   conexión se cae sin que el usuario la haya detenido.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../config/ajustes_conexion.dart';
import 'protocolo.dart';

enum EstadoConexion { desconectado, conectando, listo, reconectando, error }

class ClienteStream extends ChangeNotifier {
  final AjustesConexion ajustes;
  final String ejercicio;
  final String camara;

  static const Duration tiempoMaximoRespuesta = Duration(seconds: 2);
  static const int maximoReintentos = 5;

  ClienteStream({required this.ajustes, required this.ejercicio, required this.camara});

  WebSocket? _ws;
  EstadoConexion estado = EstadoConexion.desconectado;
  String? mensajeError;
  String? idSesion;
  String motorPose = '';
  /// Estado del contador en el servidor: desactivado | experimental | validado.
  String estadoConteo = '';
  /// Espera inicial del contador en segundos (0 = sin espera).
  double esperaConteoS = 0;
  List<List<String>> conexiones = const [];

  ResultadoPose? ultimoResultado;
  final List<Map<String, dynamic>> repeticiones = [];

  int _seq = 0;
  int? _seqEnVuelo;
  bool _enVuelo = false;
  DateTime? _momentoEnvio;
  bool _detenidoPorUsuario = false;
  int _reintentos = 0;
  Timer? _vigilante;
  Completer<Map<String, dynamic>>? _resumenPendiente;

  // Estadísticas visibles en pantalla.
  double latenciaMs = 0;
  double? _ultimaLatenciaMs;
  double fpsEfectivo = 0;
  int fotogramasPerdidos = 0;
  final List<DateTime> _marcasRespuesta = [];

  bool get puedeEnviar => estado == EstadoConexion.listo && !_enVuelo;

  /// Se llama cada vez que el cliente queda libre para enviar otro fotograma
  /// (respuesta recibida, fotograma perdido por tiempo o sesión lista), para
  /// enviar de inmediato el fotograma que ya está convertido en espera.
  VoidCallback? alQuedarLibre;

  Future<void> conectar() async {
    _detenidoPorUsuario = false;
    _cambiarEstado(_reintentos == 0 ? EstadoConexion.conectando : EstadoConexion.reconectando);
    try {
      final ws = await WebSocket.connect(ajustes.urlStream.toString())
          .timeout(const Duration(seconds: 5));
      ws.pingInterval = const Duration(seconds: 5);
      _ws = ws;
      ws.listen(_alRecibir, onDone: _alCerrarse, onError: (_) => _alCerrarse(), cancelOnError: true);
      ws.add(jsonEncode({
        'type': 'start',
        'protocol': versionProtocolo,
        'exercise': ejercicio,
        'camera': camara,
        'record': ajustes.grabarLandmarks,
        'client': {
          'device_id': ajustes.idDispositivo,
          'platform': 'android',
          'app_version': '0.2.0',
        },
        // La sesión queda a nombre del deportista que inició sesión.
        if (ajustes.tokenDeportista.isNotEmpty) 'auth_token': ajustes.tokenDeportista,
      }));
      _vigilante?.cancel();
      _vigilante = Timer.periodic(const Duration(milliseconds: 500), (_) => _vigilar());
    } catch (e) {
      mensajeError = 'No se pudo conectar con ${ajustes.host}:${ajustes.puerto} ($e)';
      _programarReconexion();
    }
  }

  /// Envía un fotograma si no hay otro pendiente. Devuelve `true` si se envió.
  ///
  /// [conversionMs]: tiempo que tardó el teléfono en convertir el fotograma a
  /// JPEG. Se envía junto con la latencia del fotograma anterior para que el
  /// servidor registre en qué etapa se va el tiempo (diagnóstico de sesión).
  bool enviarFotograma(Uint8List jpeg,
      {required int rotacion, required int ts, double? conversionMs, int? descartadosCola}) {
    final ws = _ws;
    if (!puedeEnviar || ws == null) return false;
    final seq = _seq++;
    ws.add(empaquetarFotograma(
      seq: seq,
      ts: ts,
      rotacion: rotacion,
      jpeg: jpeg,
      conversionMs: conversionMs,
      latenciaAnteriorMs: _ultimaLatenciaMs,
      perdidosPorTiempo: fotogramasPerdidos,
      descartadosCola: descartadosCola,
    ));
    _seqEnVuelo = seq;
    _enVuelo = true;
    _momentoEnvio = DateTime.now();
    return true;
  }

  /// Finaliza la sesión y devuelve el resumen calculado por el servidor.
  Future<Map<String, dynamic>?> detener() async {
    _detenidoPorUsuario = true;
    final ws = _ws;
    Map<String, dynamic>? resumen;
    if (ws != null && estado == EstadoConexion.listo) {
      _resumenPendiente = Completer();
      ws.add(jsonEncode({'type': 'stop'}));
      try {
        resumen = await _resumenPendiente!.future.timeout(const Duration(seconds: 3));
      } catch (_) {
        resumen = null;
      }
    }
    await _cerrarSocket();
    _cambiarEstado(EstadoConexion.desconectado);
    return resumen;
  }

  void _alRecibir(dynamic datos) {
    if (datos is! String) return;
    final Map<String, dynamic> msg;
    try {
      msg = jsonDecode(datos) as Map<String, dynamic>;
    } catch (_) {
      return;
    }
    switch (msg['type']) {
      case 'ready':
        idSesion = msg['session_id'] as String?;
        motorPose = msg['pose_backend'] as String? ?? '';
        estadoConteo = msg['counter_status'] as String? ?? '';
        esperaConteoS = (msg['counter_arm_s'] as num?)?.toDouble() ?? 0;
        conexiones = (msg['connections'] as List<dynamic>? ?? [])
            .map((c) => (c as List<dynamic>).cast<String>())
            .toList();
        _reintentos = 0;
        mensajeError = null;
        _enVuelo = false;
        _seqEnVuelo = null;
        _momentoEnvio = null;
        _cambiarEstado(EstadoConexion.listo);
        alQuedarLibre?.call();
        break;
      case 'pose':
        if (!_esRespuestaPendiente(msg)) break;
        final r = ResultadoPose.desdeJson(msg);
        ultimoResultado = r;
        if (r.repeticionCompletada != null) repeticiones.add(r.repeticionCompletada!);
        _registrarRespuesta();
        alQuedarLibre?.call(); // enviar antes de redibujar la pantalla
        notifyListeners();
        break;
      case 'skip':
        if (!_esRespuestaPendiente(msg)) break;
        _registrarRespuesta();
        alQuedarLibre?.call();
        break;
      case 'summary':
        _resumenPendiente?.complete(msg);
        break;
      case 'error':
        mensajeError = '${msg['message']}';
        _enVuelo = false;
        _seqEnVuelo = null;
        _momentoEnvio = null;
        // Errores fatales de inicio: no tiene sentido reintentar.
        if (['model_missing', 'model_error', 'bad_start', 'busy', 'unauthorized'].contains(msg['code'])) {
          _detenidoPorUsuario = true;
          _cambiarEstado(EstadoConexion.error);
        } else {
          notifyListeners();
        }
        break;
    }
  }

  bool _esRespuestaPendiente(Map<String, dynamic> msg) {
    final seqRecibido = msg['seq'];
    if (seqRecibido is! int || !_enVuelo || _seqEnVuelo != seqRecibido) {
      return false;
    }
    return true;
  }

  void _registrarRespuesta() {
    final ahora = DateTime.now();
    if (_momentoEnvio != null) {
      final ms = ahora.difference(_momentoEnvio!).inMicroseconds / 1000;
      _ultimaLatenciaMs = ms;
      latenciaMs = latenciaMs == 0 ? ms : latenciaMs * 0.8 + ms * 0.2;
    }
    _marcasRespuesta.add(ahora);
    _marcasRespuesta.removeWhere((t) => ahora.difference(t) > const Duration(seconds: 2));
    fpsEfectivo = _marcasRespuesta.length / 2.0;
    _enVuelo = false;
    _seqEnVuelo = null;
    _momentoEnvio = null;
  }

  void _vigilar() {
    final envio = _momentoEnvio;
    if (_enVuelo && envio != null && DateTime.now().difference(envio) > tiempoMaximoRespuesta) {
      fotogramasPerdidos++;
      _enVuelo = false;
      _seqEnVuelo = null;
      _momentoEnvio = null;
      alQuedarLibre?.call();
      notifyListeners();
    }
  }

  void _alCerrarse() {
    _ws = null;
    _enVuelo = false;
    _seqEnVuelo = null;
    _momentoEnvio = null;
    if (_resumenPendiente != null && !_resumenPendiente!.isCompleted) {
      _resumenPendiente!.complete(<String, dynamic>{});
    }
    if (_detenidoPorUsuario) {
      if (estado != EstadoConexion.error) _cambiarEstado(EstadoConexion.desconectado);
      return;
    }
    mensajeError ??= 'Se perdió la conexión con el servidor';
    _programarReconexion();
  }

  void _programarReconexion() {
    _enVuelo = false;
    _seqEnVuelo = null;
    _momentoEnvio = null;
    if (_detenidoPorUsuario || _reintentos >= maximoReintentos) {
      _cambiarEstado(EstadoConexion.error);
      return;
    }
    final espera = Duration(seconds: 1 << _reintentos); // 1, 2, 4, 8, 16 s
    _reintentos++;
    _cambiarEstado(EstadoConexion.reconectando);
    Timer(espera, () {
      if (!_detenidoPorUsuario) conectar();
    });
  }

  Future<void> _cerrarSocket() async {
    _vigilante?.cancel();
    final ws = _ws;
    _ws = null;
    await ws?.close();
  }

  void _cambiarEstado(EstadoConexion nuevo) {
    estado = nuevo;
    notifyListeners();
  }

  bool _liberado = false;

  @override
  void notifyListeners() {
    // Los temporizadores pueden dispararse después de cerrar la pantalla.
    if (!_liberado) super.notifyListeners();
  }

  @override
  void dispose() {
    _liberado = true;
    _detenidoPorUsuario = true;
    _cerrarSocket();
    super.dispose();
  }
}
