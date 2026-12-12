/// Consultas HTTP simples al servidor (estado y descubrimiento en la red).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../modelos/registro_cargas.dart';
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
/// Por internet (datos móviles, HTTPS) la primera conexión tarda más que en
/// la Wi-Fi, por eso [espera] es configurable.
Future<Map<String, dynamic>> consultarEstado(Uri urlBase,
    {String token = '', Duration espera = const Duration(seconds: 3)}) async {
  final cliente = HttpClient()..connectionTimeout = espera;
  try {
    final peticion = await cliente.getUrl(urlBase.replace(path: '/api/v1/health'));
    if (token.isNotEmpty) peticion.headers.set('X-API-Key', token);
    final respuesta = await peticion.close().timeout(espera + const Duration(seconds: 1));
    final cuerpo = await respuesta.transform(utf8.decoder).join();
    if (respuesta.statusCode != 200) {
      throw HttpException('El servidor respondió ${respuesta.statusCode}');
    }
    return jsonDecode(cuerpo) as Map<String, dynamic>;
  } finally {
    cliente.close(force: true);
  }
}

Future<dynamic> _obtenerJson(Uri url, {String token = '', String bearer = ''}) async {
  final cliente = HttpClient()..connectionTimeout = const Duration(seconds: 3);
  try {
    final peticion = await cliente.getUrl(url);
    if (token.isNotEmpty) peticion.headers.set('X-API-Key', token);
    if (bearer.isNotEmpty) peticion.headers.set('Authorization', 'Bearer $bearer');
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

/// GET /api/v1/info: indica si el servidor exige cuenta (`auth_mode`).
Future<Map<String, dynamic>> consultarInfo(Uri urlBase) async =>
    await _obtenerJson(urlBase.replace(path: '/api/v1/info')) as Map<String, dynamic>;

/// GET /api/v1/sessions: últimas sesiones registradas en el servidor.
Future<List<SesionResumida>> listarSesiones(Uri urlBase,
    {String token = '', String bearer = '', int limite = 50}) async {
  final datos = await _obtenerJson(
      urlBase.replace(path: '/api/v1/sessions', queryParameters: {'limit': '$limite'}),
      token: token, bearer: bearer) as List<dynamic>;
  return datos.map((s) => SesionResumida.desdeJson(s as Map<String, dynamic>)).toList();
}

/// GET /api/v1/sessions/{id}: resumen, diagnóstico y reglas por repetición.
Future<SesionDetallada> detalleSesion(Uri urlBase, String id, {String token = '', String bearer = ''}) async {
  final datos = await _obtenerJson(urlBase.replace(path: '/api/v1/sessions/$id'), token: token, bearer: bearer);
  return SesionDetallada.desdeJson(datos as Map<String, dynamic>);
}

/// GET /api/v1/progress: informe de progreso (experimental) del deportista.
/// El administrador puede pedir el de otro con [usuario].
Future<Map<String, dynamic>> obtenerProgreso(Uri urlBase,
    {String token = '', String bearer = '', String? usuario}) async {
  final url = urlBase.replace(
      path: '/api/v1/progress', queryParameters: usuario == null ? null : {'user_id': usuario});
  return await _obtenerJson(url, token: token, bearer: bearer) as Map<String, dynamic>;
}

/// GET /api/v1/progress/athletes: solo responde al administrador. Devuelve
/// `null` si quien consulta no lo es (403).
Future<List<Map<String, dynamic>>?> listarDeportistasProgreso(Uri urlBase,
    {String token = '', String bearer = ''}) async {
  try {
    final datos = await _obtenerJson(urlBase.replace(path: '/api/v1/progress/athletes'),
        token: token, bearer: bearer) as List<dynamic>;
    return datos.cast<Map<String, dynamic>>();
  } on HttpException catch (e) {
    if (e.message.contains('403')) return null;
    rethrow;
  }
}

// --- Registro de pesos (complemento) ------------------------------------------

/// Petición con cuerpo JSON opcional. Devuelve el JSON de la respuesta; si el
/// servidor responde con error, lanza [HttpException] con su `detail`.
Future<dynamic> _enviarJson(String metodo, Uri url, {Object? cuerpo, String token = '', String bearer = ''}) async {
  final cliente = HttpClient()..connectionTimeout = const Duration(seconds: 3);
  try {
    final peticion = await cliente.openUrl(metodo, url);
    if (token.isNotEmpty) peticion.headers.set('X-API-Key', token);
    if (bearer.isNotEmpty) peticion.headers.set('Authorization', 'Bearer $bearer');
    if (cuerpo != null) {
      peticion.headers.contentType = ContentType.json;
      peticion.add(utf8.encode(jsonEncode(cuerpo)));
    }
    final respuesta = await peticion.close().timeout(const Duration(seconds: 6));
    final texto = await respuesta.transform(utf8.decoder).join();
    if (respuesta.statusCode >= 300) {
      String detalle = 'El servidor respondió ${respuesta.statusCode}';
      try {
        final d = (jsonDecode(texto) as Map<String, dynamic>)['detail'];
        if (d is String) detalle = d;
        if (d is List && d.isNotEmpty) detalle = 'Datos no válidos: ${(d.first as Map)['msg']}';
      } catch (_) {}
      throw HttpException(detalle);
    }
    return texto.isEmpty ? null : jsonDecode(texto);
  } finally {
    cliente.close(force: true);
  }
}

/// GET /api/v1/loads: anotaciones del deportista, de la más reciente a la más antigua.
Future<List<CargaRegistrada>> listarCargas(Uri urlBase,
    {String token = '', String bearer = '', String? usuario}) async {
  final datos = await _obtenerJson(
      urlBase.replace(path: '/api/v1/loads', queryParameters: usuario == null ? null : {'user_id': usuario}),
      token: token,
      bearer: bearer) as List<dynamic>;
  return datos.map((c) => CargaRegistrada.desdeJson(c as Map<String, dynamic>)).toList();
}

/// GET /api/v1/loads/summary: carga máxima, volumen y 1RM estimado por día.
Future<ResumenCargas> resumenCargas(Uri urlBase, {String token = '', String bearer = '', String? usuario}) async {
  final datos = await _obtenerJson(
      urlBase.replace(path: '/api/v1/loads/summary', queryParameters: usuario == null ? null : {'user_id': usuario}),
      token: token,
      bearer: bearer);
  return ResumenCargas.desdeJson(datos as Map<String, dynamic>);
}

/// POST /api/v1/loads: anota una carga en la cuenta propia.
Future<CargaRegistrada> registrarCarga(Uri urlBase, Map<String, dynamic> carga,
    {String token = '', String bearer = ''}) async {
  final datos =
      await _enviarJson('POST', urlBase.replace(path: '/api/v1/loads'), cuerpo: carga, token: token, bearer: bearer);
  return CargaRegistrada.desdeJson(datos as Map<String, dynamic>);
}

/// DELETE /api/v1/loads/{id}.
Future<void> borrarCarga(Uri urlBase, int id, {String token = '', String bearer = ''}) async {
  await _enviarJson('DELETE', urlBase.replace(path: '/api/v1/loads/$id'), token: token, bearer: bearer);
}

/// Direcciones de difusión: la general y la de cada red IPv4 del teléfono
/// (supone máscara /24, la habitual en redes domésticas). Algunos routers o
/// teléfonos descartan 255.255.255.255 pero dejan pasar la de la subred.
Future<List<InternetAddress>> _destinosDifusion() async {
  final destinos = <String>{'255.255.255.255'};
  try {
    for (final i in await NetworkInterface.list(type: InternetAddressType.IPv4)) {
      for (final a in i.addresses) {
        final p = a.address.split('.');
        if (!a.isLoopback && p.length == 4) destinos.add('${p[0]}.${p[1]}.${p[2]}.255');
      }
    }
  } catch (_) {
    // Sin acceso a las interfaces: se usa solo la difusión general.
  }
  return destinos.map(InternetAddress.new).toList();
}

/// Busca el servidor en la red Wi-Fi mediante un mensaje UDP de difusión,
/// repetido varias veces durante [espera]. Devuelve `null` si nadie responde
/// (p. ej., si la red bloquea la difusión); en ese caso se puede indicar la
/// dirección en Ajustes.
Future<ServidorEncontrado?> buscarServidor({Duration espera = const Duration(seconds: 3)}) async {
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
  final destinos = await _destinosDifusion();
  void enviar() {
    if (completer.isCompleted) return;
    for (final d in destinos) {
      try {
        socket.send(utf8.encode(mensajeDescubrimiento), d, puertoDescubrimiento);
      } catch (_) {
        // Un destino no válido en esta red no impide probar los demás.
      }
    }
  }

  enviar();
  final reenvio = Timer.periodic(const Duration(milliseconds: 800), (_) => enviar());
  final temporizador = Timer(espera, () {
    if (!completer.isCompleted) completer.complete(null);
  });
  final resultado = await completer.future;
  reenvio.cancel();
  temporizador.cancel();
  await suscripcion.cancel();
  socket.close();
  return resultado;
}
