/// Conexión automática con el servidor de la laptop.
///
/// La persona no escribe ninguna dirección: la app prueba primero la última
/// dirección que funcionó y, si no responde, busca el servidor en la red Wi-Fi
/// (descubrimiento UDP, ver `cliente_api.dart`). Así también se recupera sola
/// cuando la laptop cambia de IP. Si no está en la misma red (datos móviles u
/// otra Wi-Fi), usa la dirección de internet del servidor (HTTPS), si existe.
library;

import 'cliente_api.dart';

enum EstadoServidor { buscando, conectado, modeloNoListo, noEncontrado }

/// Consulta `/api/v1/health` en una dirección; lanza una excepción si no responde.
typedef ProbarServidor = Future<Map<String, dynamic>> Function(String host, int puerto);

/// Consulta `/api/v1/health` en una dirección completa (internet, HTTPS).
typedef ProbarUrl = Future<Map<String, dynamic>> Function(Uri base);

/// Busca el servidor en la red; `null` si nadie responde.
typedef BuscarServidor = Future<ServidorEncontrado?> Function();

class ResultadoConexion {
  final EstadoServidor estado;
  final String host;
  final int puerto;
  final String nombre;

  /// Detalle del modelo de pose informado por el servidor.
  final String detalle;

  /// `true` si la conexión es por internet (HTTPS/WSS).
  final bool seguro;

  const ResultadoConexion(this.estado,
      {this.host = '', this.puerto = 8000, this.nombre = '', this.detalle = '', this.seguro = false});

  bool get listo => estado == EstadoServidor.conectado;
}

class ConectorAutomatico {
  final ProbarServidor probar;
  final BuscarServidor buscar;

  /// Dirección de internet del servidor; `null` = solo red local.
  final Uri? urlPublica;
  final ProbarUrl? probarUrl;

  const ConectorAutomatico({required this.probar, required this.buscar, this.urlPublica, this.probarUrl});

  /// 1) Última dirección local que funcionó; 2) búsqueda en la Wi-Fi;
  /// 3) dirección de internet. En la misma Wi-Fi se prefiere la red local
  /// porque es más rápida y no consume datos.
  Future<ResultadoConexion> conectar({String hostGuardado = '', int puertoGuardado = 8000, bool seguroGuardado = false}) async {
    if (hostGuardado.isNotEmpty && !seguroGuardado) {
      final r = await _probar(hostGuardado, puertoGuardado, '');
      if (r != null) return r;
    }
    ServidorEncontrado? s;
    try {
      s = await buscar();
    } catch (_) {
      s = null;
    }
    if (s != null) {
      final r = await _probar(s.host, s.puerto, s.nombre);
      if (r != null) return r;
    }
    final publica = await _probarPublica();
    if (publica != null) return publica;
    return const ResultadoConexion(EstadoServidor.noEncontrado);
  }

  /// Comprueba que la dirección actual siga respondiendo.
  Future<bool> sigueConectado(String host, int puerto, {bool seguro = false}) async {
    if (host.isEmpty) return false;
    if (seguro) return (await _probarPublica())?.listo == true;
    return (await _probar(host, puerto, ''))?.listo == true;
  }

  Future<ResultadoConexion?> _probarPublica() async {
    final u = urlPublica, p = probarUrl;
    if (u == null || p == null) return null;
    return _probar(u.host, u.hasPort ? u.port : 443, 'internet', seguro: true, consulta: () => p(u));
  }

  Future<ResultadoConexion?> _probar(String host, int puerto, String nombre,
      {bool seguro = false, Future<Map<String, dynamic>> Function()? consulta}) async {
    try {
      final salud = await (consulta ?? () => probar(host, puerto))();
      final modelo = salud['model'] as Map<String, dynamic>? ?? {};
      return ResultadoConexion(
        modelo['ready'] == true ? EstadoServidor.conectado : EstadoServidor.modeloNoListo,
        host: host,
        puerto: puerto,
        nombre: nombre,
        detalle: '${modelo['detail'] ?? ''}',
        seguro: seguro,
      );
    } catch (_) {
      return null;
    }
  }
}

/// Texto para la persona usuaria (sin términos técnicos).
String textoEstadoServidor(ResultadoConexion? r) => switch (r?.estado) {
      null || EstadoServidor.buscando => 'Conectando con el equipo de análisis…',
      EstadoServidor.conectado => r!.seguro
          ? 'Conectado por internet. Todo listo para analizar.'
          : 'Conectado. Todo listo para analizar.',
      EstadoServidor.modeloNoListo => 'El equipo de análisis respondió, pero todavía no está listo. '
          'Espera un momento.',
      EstadoServidor.noEncontrado => 'No se encuentra el equipo de análisis. Comprueba que tengas '
          'conexión (Wi-Fi o datos móviles) y que la laptop esté encendida con el programa abierto. '
          'Se sigue buscando automáticamente.',
    };
