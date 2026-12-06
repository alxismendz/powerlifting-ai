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

// --- Deportistas: cuenta, perfil e historial propio -------------------------

/// Error de la cuenta con el mensaje del servidor (p. ej. contraseña incorrecta).
class ErrorCuenta implements Exception {
  final int codigo;
  final String mensaje;
  const ErrorCuenta(this.codigo, this.mensaje);

  /// El token ya no sirve (vencido, cerrado o contraseña cambiada).
  bool get sesionVencida => codigo == 401;

  @override
  String toString() => mensaje;
}

class Deportista {
  final String id;
  final String usuario;
  final String nombre;
  final String? sexo; // 'M' | 'F'
  final int? anioNacimiento;
  final double? pesoCorporalKg;
  final String? categoria;
  final int sesiones;

  const Deportista({
    required this.id,
    required this.usuario,
    required this.nombre,
    this.sexo,
    this.anioNacimiento,
    this.pesoCorporalKg,
    this.categoria,
    this.sesiones = 0,
  });

  factory Deportista.desdeJson(Map<String, dynamic> j) => Deportista(
        id: j['id'] as String,
        usuario: j['username'] as String? ?? '',
        nombre: j['display_name'] as String? ?? '',
        sexo: j['sex'] as String?,
        anioNacimiento: (j['birth_year'] as num?)?.toInt(),
        pesoCorporalKg: (j['body_weight_kg'] as num?)?.toDouble(),
        categoria: j['weight_class'] as String?,
        sesiones: (j['sessions'] as num?)?.toInt() ?? 0,
      );
}

/// Resultado de registrarse o iniciar sesión.
class AccesoDeportista {
  final String token;
  final Deportista deportista;
  const AccesoDeportista(this.token, this.deportista);
}

String _mensajeDeError(int codigo, String cuerpo) {
  try {
    final d = (jsonDecode(cuerpo) as Map<String, dynamic>)['detail'];
    if (d is String) return d;
    if (d is List && d.isNotEmpty) {
      // Validación de FastAPI: [{loc: [..., campo], msg: ...}]
      final e = d.first as Map<String, dynamic>;
      final campo = (e['loc'] as List?)?.last;
      const nombres = {
        'username': 'Usuario',
        'password': 'Contraseña',
        'display_name': 'Nombre',
        'body_weight_kg': 'Peso corporal',
        'birth_year': 'Año de nacimiento',
        'weight_class': 'Categoría',
      };
      final msg = '${e['msg']}'.replaceFirst('Value error, ', '');
      return campo == null ? msg : '${nombres[campo] ?? campo}: $msg';
    }
  } catch (_) {
    // Cuerpo no JSON: se usa el código.
  }
  return 'El servidor respondió $codigo';
}

Future<dynamic> _peticionCuenta(String metodo, Uri url, {String token = '', Object? cuerpo}) async {
  final cliente = HttpClient()..connectionTimeout = const Duration(seconds: 4);
  try {
    final peticion = await cliente.openUrl(metodo, url);
    if (token.isNotEmpty) peticion.headers.set('Authorization', 'Bearer $token');
    if (cuerpo != null) {
      peticion.headers.contentType = ContentType.json;
      peticion.write(jsonEncode(cuerpo));
    }
    final respuesta = await peticion.close().timeout(const Duration(seconds: 8));
    final texto = await respuesta.transform(utf8.decoder).join();
    if (respuesta.statusCode >= 300) {
      throw ErrorCuenta(respuesta.statusCode, _mensajeDeError(respuesta.statusCode, texto));
    }
    return texto.isEmpty ? null : jsonDecode(texto);
  } on SocketException {
    throw const ErrorCuenta(0, 'No se pudo contactar con el servidor. Revisa la conexión Wi-Fi.');
  } on TimeoutException {
    throw const ErrorCuenta(0, 'El servidor no respondió a tiempo.');
  } finally {
    cliente.close(force: true);
  }
}

AccesoDeportista _acceso(dynamic j) {
  final m = j as Map<String, dynamic>;
  return AccesoDeportista(m['token'] as String, Deportista.desdeJson(m['athlete'] as Map<String, dynamic>));
}

Future<AccesoDeportista> iniciarSesion(Uri urlBase, String usuario, String contrasena) async =>
    _acceso(await _peticionCuenta('POST', urlBase.replace(path: '/api/v1/auth/login'),
        cuerpo: {'username': usuario.trim(), 'password': contrasena}));

Future<AccesoDeportista> registrarDeportista(Uri urlBase, Map<String, dynamic> datos) async =>
    _acceso(await _peticionCuenta('POST', urlBase.replace(path: '/api/v1/auth/register'), cuerpo: datos));

Future<void> cerrarSesionDeportista(Uri urlBase, String token) async {
  await _peticionCuenta('POST', urlBase.replace(path: '/api/v1/auth/logout'), token: token);
}

Future<Deportista> miPerfil(Uri urlBase, String token) async => Deportista.desdeJson(
    await _peticionCuenta('GET', urlBase.replace(path: '/api/v1/me'), token: token) as Map<String, dynamic>);

/// Actualiza el perfil. Si cambia la contraseña, devuelve también el token nuevo.
Future<(Deportista, String?)> actualizarPerfil(Uri urlBase, String token, Map<String, dynamic> cambios) async {
  final j = await _peticionCuenta('PUT', urlBase.replace(path: '/api/v1/me'), token: token, cuerpo: cambios)
      as Map<String, dynamic>;
  return (Deportista.desdeJson(j), j['token'] as String?);
}

Future<List<SesionResumida>> misSesiones(Uri urlBase, String token, {int limite = 100}) async {
  final datos = await _peticionCuenta(
      'GET', urlBase.replace(path: '/api/v1/me/sessions', queryParameters: {'limit': '$limite'}),
      token: token) as List<dynamic>;
  return datos.map((s) => SesionResumida.desdeJson(s as Map<String, dynamic>)).toList();
}

Future<SesionDetallada> miDetalleSesion(Uri urlBase, String id, String token) async =>
    SesionDetallada.desdeJson(
        await _peticionCuenta('GET', urlBase.replace(path: '/api/v1/me/sessions/$id'), token: token)
            as Map<String, dynamic>);
