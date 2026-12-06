/// Conexión automática con el servidor de la laptop.
///
/// La persona no escribe ninguna dirección: la app prueba primero la última
/// dirección que funcionó y, si no responde, busca el servidor en la red Wi-Fi
/// (descubrimiento UDP, ver `cliente_api.dart`). Así también se recupera sola
/// cuando la laptop cambia de IP.
library;

import 'cliente_api.dart';

enum EstadoServidor { buscando, conectado, modeloNoListo, noEncontrado }

/// Consulta `/api/v1/health` en una dirección; lanza una excepción si no responde.
typedef ProbarServidor = Future<Map<String, dynamic>> Function(String host, int puerto);

/// Busca el servidor en la red; `null` si nadie responde.
typedef BuscarServidor = Future<ServidorEncontrado?> Function();

class ResultadoConexion {
  final EstadoServidor estado;
  final String host;
  final int puerto;
  final String nombre;

  /// Detalle del modelo de pose informado por el servidor.
  final String detalle;

  const ResultadoConexion(this.estado, {this.host = '', this.puerto = 8000, this.nombre = '', this.detalle = ''});

  bool get listo => estado == EstadoServidor.conectado;
}

class ConectorAutomatico {
  final ProbarServidor probar;
  final BuscarServidor buscar;

  const ConectorAutomatico({required this.probar, required this.buscar});

  /// 1) Última dirección que funcionó; 2) búsqueda en la Wi-Fi.
  Future<ResultadoConexion> conectar({String hostGuardado = '', int puertoGuardado = 8000}) async {
    if (hostGuardado.isNotEmpty) {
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
    return const ResultadoConexion(EstadoServidor.noEncontrado);
  }

  /// Comprueba que la dirección actual siga respondiendo.
  Future<bool> sigueConectado(String host, int puerto) async =>
      host.isNotEmpty && (await _probar(host, puerto, ''))?.listo == true;

  Future<ResultadoConexion?> _probar(String host, int puerto, String nombre) async {
    try {
      final salud = await probar(host, puerto);
      final modelo = salud['model'] as Map<String, dynamic>? ?? {};
      return ResultadoConexion(
        modelo['ready'] == true ? EstadoServidor.conectado : EstadoServidor.modeloNoListo,
        host: host,
        puerto: puerto,
        nombre: nombre,
        detalle: '${modelo['detail'] ?? ''}',
      );
    } catch (_) {
      return null;
    }
  }
}

/// Texto para la persona usuaria (sin términos técnicos).
String textoEstadoServidor(ResultadoConexion? r) => switch (r?.estado) {
      null || EstadoServidor.buscando => 'Conectando con el equipo de análisis…',
      EstadoServidor.conectado => 'Conectado. Todo listo para analizar.',
      EstadoServidor.modeloNoListo => 'El equipo de análisis respondió, pero todavía no está listo. '
          'Espera un momento.',
      EstadoServidor.noEncontrado => 'No se encuentra el equipo de análisis. Comprueba que la laptop esté '
          'encendida con el programa abierto y que el teléfono esté en la misma red Wi-Fi. '
          'Se sigue buscando automáticamente.',
    };
