/// Llamadas HTTP de cuentas de deportistas (`/api/v1/auth`).
///
/// La contraseña solo viaja al servidor (por HTTPS cuando se usa la dirección
/// de internet) y nunca se guarda en el teléfono.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

class ErrorCuenta implements Exception {
  final int codigo;
  final String mensaje;
  const ErrorCuenta(this.codigo, this.mensaje);

  @override
  String toString() => mensaje;
}

/// Tokens que entrega el servidor al verificar, iniciar sesión o renovar.
class TokensCuenta {
  final String acceso;
  final String renovacion;
  final DateTime venceAcceso;
  const TokensCuenta(this.acceso, this.renovacion, this.venceAcceso);

  factory TokensCuenta.desdeJson(Map<String, dynamic> j) => TokensCuenta(
        j['access_token'] as String,
        j['refresh_token'] as String,
        DateTime.now().add(Duration(seconds: (j['expires_in'] as num?)?.toInt() ?? 3600)),
      );
}

/// Datos de competencia que se envían al registrarse o al actualizar el perfil.
class PerfilDeportista {
  final DateTime fechaNacimiento;
  final String sexo; // F | M
  final double estaturaCm;
  final String modalidad; // raw | equipado
  final String? club;

  const PerfilDeportista({
    required this.fechaNacimiento,
    required this.sexo,
    required this.estaturaCm,
    this.modalidad = 'raw',
    this.club,
  });

  Map<String, dynamic> aJson() => {
        'birth_date': '${fechaNacimiento.year.toString().padLeft(4, '0')}-'
            '${fechaNacimiento.month.toString().padLeft(2, '0')}-'
            '${fechaNacimiento.day.toString().padLeft(2, '0')}',
        'sex': sexo,
        'height_cm': estaturaCm,
        'modality': modalidad,
        if (club != null && club!.trim().isNotEmpty) 'club': club!.trim(),
      };
}

/// Convierte la respuesta de error del servidor en un texto para la persona.
String mensajeDeError(int codigo, String cuerpo) {
  try {
    final detalle = (jsonDecode(cuerpo) as Map<String, dynamic>)['detail'];
    if (detalle is String) return detalle;
    if (detalle is List && detalle.isNotEmpty) {
      return detalle.map((e) {
        final m = '${(e as Map<String, dynamic>)['msg'] ?? ''}';
        return m.replaceFirst(RegExp(r'^Value error, '), '');
      }).toSet().join('\n');
    }
  } catch (_) {
    // Cuerpo no JSON: se usa el mensaje genérico.
  }
  return 'El servidor respondió con un error ($codigo).';
}

class ClienteCuenta {
  final Uri urlBase;
  const ClienteCuenta(this.urlBase);

  Future<Map<String, dynamic>> _peticion(String metodo, String ruta,
      {Map<String, dynamic>? cuerpo, String? bearer}) async {
    final cliente = HttpClient()..connectionTimeout = const Duration(seconds: 6);
    try {
      final peticion = await cliente.openUrl(metodo, urlBase.replace(path: '/api/v1$ruta'));
      if (bearer != null) peticion.headers.set('Authorization', 'Bearer $bearer');
      if (cuerpo != null) {
        peticion.headers.contentType = ContentType.json;
        peticion.write(jsonEncode(cuerpo));
      }
      final respuesta = await peticion.close().timeout(const Duration(seconds: 20));
      final texto = await respuesta.transform(utf8.decoder).join();
      if (respuesta.statusCode < 200 || respuesta.statusCode >= 300) {
        throw ErrorCuenta(respuesta.statusCode, mensajeDeError(respuesta.statusCode, texto));
      }
      final datos = texto.isEmpty ? <String, dynamic>{} : jsonDecode(texto);
      return datos is Map<String, dynamic> ? datos : {'items': datos};
    } on SocketException {
      throw const ErrorCuenta(0, 'No hay conexión con el equipo de análisis.');
    } on TimeoutException {
      throw const ErrorCuenta(0, 'El equipo de análisis tardó demasiado en responder.');
    } finally {
      cliente.close(force: true);
    }
  }

  Future<String> textoConsentimiento() async =>
      (await _peticion('GET', '/auth/consent'))['text'] as String? ?? '';

  Future<void> registrar({
    required String nombre,
    required String apellido,
    required String correo,
    String? telefono,
    required String contrasena,
    required bool consentimiento,
    required bool consentimientoInvestigacion,
    required PerfilDeportista perfil,
    required double pesoKg,
  }) =>
      _peticion('POST', '/auth/register', cuerpo: {
        'first_name': nombre,
        'last_name': apellido,
        'email': correo,
        if (telefono != null && telefono.trim().isNotEmpty) 'phone': telefono.trim(),
        'password': contrasena,
        'consent': consentimiento,
        'research_consent': consentimientoInvestigacion,
        'profile': perfil.aJson(),
        'weight_kg': pesoKg,
      });

  Future<TokensCuenta> verificar(String correo, String codigo) async => TokensCuenta.desdeJson(
      await _peticion('POST', '/auth/verify', cuerpo: {'email': correo, 'code': codigo}));

  Future<void> reenviarCodigo(String correo) =>
      _peticion('POST', '/auth/resend-code', cuerpo: {'email': correo});

  Future<TokensCuenta> iniciarSesion(String correo, String contrasena) async =>
      TokensCuenta.desdeJson(await _peticion('POST', '/auth/login',
          cuerpo: {'email': correo, 'password': contrasena}));

  Future<TokensCuenta> renovar(String tokenRenovacion) async => TokensCuenta.desdeJson(
      await _peticion('POST', '/auth/refresh', cuerpo: {'refresh_token': tokenRenovacion}));

  Future<void> cerrarSesion(String acceso) => _peticion('POST', '/auth/logout', bearer: acceso);

  Future<void> olvideContrasena(String correo) =>
      _peticion('POST', '/auth/password/forgot', cuerpo: {'email': correo});

  Future<void> restablecerContrasena(String correo, String codigo, String nueva) =>
      _peticion('POST', '/auth/password/reset',
          cuerpo: {'email': correo, 'code': codigo, 'new_password': nueva});

  Future<Map<String, dynamic>> miCuenta(String acceso) => _peticion('GET', '/auth/me', bearer: acceso);

  Future<Map<String, dynamic>> actualizarPerfil(String acceso, PerfilDeportista perfil) =>
      _peticion('PUT', '/auth/me/profile', cuerpo: perfil.aJson(), bearer: acceso);

  Future<Map<String, dynamic>> registrarPeso(String acceso, double pesoKg) =>
      _peticion('POST', '/auth/me/weight', cuerpo: {'weight_kg': pesoKg}, bearer: acceso);

  Future<void> eliminarCuenta(String acceso, String contrasena) =>
      _peticion('DELETE', '/auth/me', cuerpo: {'password': contrasena}, bearer: acceso);
}
