/// Sesión del deportista guardada en el almacenamiento cifrado del sistema
/// operativo (Android Keystore / iOS Keychain), nunca en texto plano.
library;

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'cliente_cuenta.dart';

/// Abstracción del almacenamiento para poder probar sin el plugin nativo.
abstract class AlmacenSeguro {
  Future<String?> leer(String clave);
  Future<void> escribir(String clave, String valor);
  Future<void> borrar(String clave);
}

class AlmacenSeguroNativo implements AlmacenSeguro {
  static const _almacen = FlutterSecureStorage();
  const AlmacenSeguroNativo();

  @override
  Future<String?> leer(String clave) => _almacen.read(key: clave);

  @override
  Future<void> escribir(String clave, String valor) => _almacen.write(key: clave, value: valor);

  @override
  Future<void> borrar(String clave) => _almacen.delete(key: clave);
}

class SesionCuenta {
  final AlmacenSeguro almacen;
  String correo = '';
  String nombre = '';
  String _acceso = '';
  String _renovacion = '';
  DateTime _venceAcceso = DateTime.fromMillisecondsSinceEpoch(0);

  SesionCuenta({this.almacen = const AlmacenSeguroNativo()});

  bool get iniciada => _renovacion.isNotEmpty;

  static const _claves = ['correo', 'nombre', 'acceso', 'renovacion', 'vence'];

  Future<void> cargar() async {
    correo = await almacen.leer('correo') ?? '';
    nombre = await almacen.leer('nombre') ?? '';
    _acceso = await almacen.leer('acceso') ?? '';
    _renovacion = await almacen.leer('renovacion') ?? '';
    _venceAcceso = DateTime.fromMillisecondsSinceEpoch(int.tryParse(await almacen.leer('vence') ?? '') ?? 0);
  }

  Future<void> guardarTokens(TokensCuenta t, {String? correo, String? nombre}) async {
    _acceso = t.acceso;
    _renovacion = t.renovacion;
    _venceAcceso = t.venceAcceso;
    if (correo != null) this.correo = correo;
    if (nombre != null) this.nombre = nombre;
    await almacen.escribir('correo', this.correo);
    await almacen.escribir('nombre', this.nombre);
    await almacen.escribir('acceso', _acceso);
    await almacen.escribir('renovacion', _renovacion);
    await almacen.escribir('vence', '${_venceAcceso.millisecondsSinceEpoch}');
  }

  Future<void> olvidar() async {
    _acceso = _renovacion = nombre = '';
    _venceAcceso = DateTime.fromMillisecondsSinceEpoch(0);
    for (final c in _claves) {
      if (c != 'correo') await almacen.borrar(c);
    }
  }

  /// Token de acceso vigente; lo renueva si vence en menos de 2 minutos.
  /// Devuelve `null` si la sesión ya no es válida (hay que iniciar sesión).
  Future<String?> tokenVigente(ClienteCuenta cliente, {DateTime? ahora}) async {
    if (!iniciada) return null;
    final t = ahora ?? DateTime.now();
    if (_acceso.isNotEmpty && _venceAcceso.isAfter(t.add(const Duration(minutes: 2)))) return _acceso;
    try {
      await guardarTokens(await cliente.renovar(_renovacion));
      return _acceso;
    } on ErrorCuenta catch (e) {
      if (e.codigo == 401) await olvidar();
      return null;
    }
  }
}
