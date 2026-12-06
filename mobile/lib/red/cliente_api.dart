/// Consultas HTTP simples al servidor (estado y descubrimiento en la red).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../modelos/sesion_registrada.dart';

const int puertoDescubrimiento = 37020;
const String mensajeDescubrimiento = 'POWERLIFTING_AI_DISCOVER';

class ServidorEncontrado {
  final String host;
  final int puerto;
  final String nombre;
  const ServidorEncontrado(this.host, this.puerto, this.nombre);
}

/// GET /api/v1/health. Lanza una excepción si el servidor no responde.
Future<Map<String, dynamic>> consultarEstado(Uri urlBase, {String token = ''}) async {
  final cliente = HttpClient()..connectionTimeout = const Duration(seconds: 3);
  try {
    final peticion = await cliente.getUrl(urlBase.replace(path: '/api/v1/health'));
    if (token.isNotEmpty) peticion.headers.set('X-API-Key', token);
    final respuesta = await peticion.close().timeout(const Duration(seconds: 4));
    final cuerpo = await respuesta.transform(utf8.decoder).join();
    if (respuesta.statusCode != 200) {
      throw HttpException('El servidor respondió ${respuesta.statusCode}');
    }
    return jsonDecode(cuerpo) as Map<String, dynamic>;
  } finally {
    cliente.close(force: true);
  }
}

Future<dynamic> _obtenerJson(Uri url, {String token = ''}) async {
  final cliente = HttpClient()..connectionTimeout = const Duration(seconds: 3);
  try {
    final peticion = await cliente.getUrl(url);
    if (token.isNotEmpty) peticion.headers.set('X-API-Key', token);
    final respuesta = await peticion.close().timeout(const Duration(seconds: 6));
    final cuerpo = await respuesta.transform(utf8.decoder).join();
    if (respuesta.statusCode != 200) {
      throw HttpException('El servidor respondió ${respuesta.statusCode}');
    }
    return jsonDecode(cuerpo);
  } finally {
    cliente.close(force: true);
  }
}

/// GET /api/v1/sessions: últimas sesiones registradas en el servidor.
Future<List<SesionResumida>> listarSesiones(Uri urlBase, {String token = '', int limite = 50}) async {
  final datos = await _obtenerJson(
      urlBase.replace(path: '/api/v1/sessions', queryParameters: {'limit': '$limite'}),
      token: token) as List<dynamic>;
  return datos.map((s) => SesionResumida.desdeJson(s as Map<String, dynamic>)).toList();
}

/// GET /api/v1/sessions/{id}: resumen, diagnóstico y reglas por repetición.
Future<SesionDetallada> detalleSesion(Uri urlBase, String id, {String token = ''}) async {
  final datos = await _obtenerJson(urlBase.replace(path: '/api/v1/sessions/$id'), token: token);
  return SesionDetallada.desdeJson(datos as Map<String, dynamic>);
}

/// Busca el servidor en la red Wi-Fi mediante un mensaje UDP de difusión.
/// Devuelve `null` si nadie responde (p. ej., si el router bloquea el
/// broadcast); en ese caso se barre la subred (ver conexion_automatica.dart).
Future<ServidorEncontrado?> buscarServidor(
    {Duration espera = const Duration(seconds: 3), List<String> difusionesExtra = const []}) async {
  final socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
  socket.broadcastEnabled = true;
  final completer = Completer<ServidorEncontrado?>();
  final suscripcion = socket.listen((evento) {
    if (evento != RawSocketEvent.read) return;
    final datagrama = socket.receive();
    if (datagrama == null || completer.isCompleted) return;
    try {
      final datos = jsonDecode(utf8.decode(datagrama.data)) as Map<String, dynamic>;
      if (datos['service'] == 'powerlifting_ai') {
        completer.complete(ServidorEncontrado(
          datagrama.address.address,
          datos['port'] as int? ?? 8000,
          datos['name'] as String? ?? 'servidor',
        ));
      }
    } catch (_) {
      // Respuesta ajena al sistema: se ignora.
    }
  });
  // Algunos teléfonos o routers descartan 255.255.255.255: se envía también a
  // la dirección de difusión de cada red local (p. ej. 192.168.1.255).
  for (final destino in {'255.255.255.255', ...difusionesExtra}) {
    try {
      socket.send(utf8.encode(mensajeDescubrimiento), InternetAddress(destino), puertoDescubrimiento);
    } catch (_) {
      // Dirección no válida o red no disponible: se prueba la siguiente.
    }
  }
  final temporizador = Timer(espera, () {
    if (!completer.isCompleted) completer.complete(null);
  });
  final resultado = await completer.future;
  temporizador.cancel();
  await suscripcion.cancel();
  socket.close();
  return resultado;
}
