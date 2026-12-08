import 'package:camera/camera.dart' show ResolutionPreset;
import 'package:flutter_test/flutter_test.dart';
import 'package:powerlifting_ai_movil/config/ajustes_conexion.dart';
import 'package:powerlifting_ai_movil/cuenta/cliente_cuenta.dart';
import 'package:powerlifting_ai_movil/cuenta/sesion_cuenta.dart';
import 'package:powerlifting_ai_movil/pantallas/pantallas_cuenta.dart';
import 'package:powerlifting_ai_movil/red/cliente_api.dart';
import 'package:powerlifting_ai_movil/red/cliente_stream.dart';
import 'package:powerlifting_ai_movil/red/conexion_automatica.dart';

class _AlmacenMemoria implements AlmacenSeguro {
  final datos = <String, String>{};
  @override
  Future<String?> leer(String clave) async => datos[clave];
  @override
  Future<void> escribir(String clave, String valor) async => datos[clave] = valor;
  @override
  Future<void> borrar(String clave) async => datos.remove(clave);
}

class _ClienteFalso extends ClienteCuenta {
  int renovaciones = 0;
  bool rechazar = false;
  _ClienteFalso() : super(Uri.parse('http://x'));

  @override
  Future<TokensCuenta> renovar(String tokenRenovacion) async {
    renovaciones++;
    if (rechazar) throw const ErrorCuenta(401, 'vencida');
    return TokensCuenta('acceso$renovaciones', 'renov$renovaciones', DateTime.now().add(const Duration(hours: 1)));
  }
}

Map<String, dynamic> _salud() => {
      'status': 'ok',
      'model': {'ready': true, 'detail': 'ok'},
    };

void main() {
  test('sin Wi-Fi común usa la dirección de internet (HTTPS)', () async {
    final c = ConectorAutomatico(
      probar: (h, p) async => throw Exception('sin respuesta'),
      buscar: () async => null,
      urlPublica: Uri.parse('https://laptop.red.ts.net'),
      probarUrl: (u) async => _salud(),
    );
    final r = await c.conectar(hostGuardado: '192.168.1.5');
    expect(r.listo, isTrue);
    expect((r.host, r.puerto, r.seguro), ('laptop.red.ts.net', 443, true));
    expect(await c.sigueConectado(r.host, r.puerto, seguro: true), isTrue);
  });

  test('en la misma Wi-Fi prefiere la red local aunque haya dirección de internet', () async {
    var publicas = 0;
    final c = ConectorAutomatico(
      probar: (h, p) async => _salud(),
      buscar: () async => const ServidorEncontrado('192.168.1.9', 8000, 'laptop'),
      urlPublica: Uri.parse('https://laptop.red.ts.net'),
      probarUrl: (u) async {
        publicas++;
        return _salud();
      },
    );
    final r = await c.conectar();
    expect((r.host, r.seguro), ('192.168.1.9', false));
    expect(publicas, 0);
  });

  test('las URL de la conexión por internet usan https y wss; el token de la cuenta va en la cabecera', () {
    final a = AjustesConexion(host: 'laptop.red.ts.net', puerto: 443, seguro: true, urlPublica: 'http://inseguro')
      ..tokenCuenta = 'abc';
    expect(a.urlBase.toString(), 'https://laptop.red.ts.net');
    expect(a.urlStream.toString(), 'wss://laptop.red.ts.net:443/ws/v1/stream');
    expect(a.cabecerasStream, {'Authorization': 'Bearer abc'});
    expect(a.uriPublica, isNull, reason: 'solo se acepta https');
  });

  test('la sesión renueva el token vencido y se olvida si el servidor la rechaza', () async {
    final almacen = _AlmacenMemoria();
    final s = SesionCuenta(almacen: almacen);
    final cliente = _ClienteFalso();
    expect(await s.tokenVigente(cliente), isNull);
    await s.guardarTokens(TokensCuenta('a0', 'r0', DateTime.now().add(const Duration(minutes: 30))),
        correo: 'ana@example.com', nombre: 'Ana');
    expect(await s.tokenVigente(cliente), 'a0');
    expect(cliente.renovaciones, 0);
    // Cerca del vencimiento se renueva.
    expect(await s.tokenVigente(cliente, ahora: DateTime.now().add(const Duration(minutes: 29))), 'acceso1');
    // Se recupera desde el almacenamiento cifrado.
    final otra = SesionCuenta(almacen: almacen);
    await otra.cargar();
    expect((otra.iniciada, otra.nombre), (true, 'Ana'));
    cliente.rechazar = true;
    expect(await otra.tokenVigente(cliente, ahora: DateTime.now().add(const Duration(days: 1))), isNull);
    expect(otra.iniciada, isFalse);
    expect(almacen.datos['correo'], 'ana@example.com', reason: 'el correo se recuerda para el próximo inicio');
  });

  test('mensajes de error del servidor legibles', () {
    expect(mensajeDeError(409, '{"detail": "Este correo ya está registrado"}'), 'Este correo ya está registrado');
    expect(
        mensajeDeError(422, '{"detail": [{"msg": "Value error, Correo no válido"}, {"msg": "Value error, Teléfono no válido"}]}'),
        'Correo no válido\nTeléfono no válido');
    expect(mensajeDeError(500, 'html'), contains('500'));
  });

  test('validaciones del formulario', () {
    expect(validarCorreo('ana@example.com'), isNull);
    expect(validarCorreo('ana@'), isNotNull);
    expect(validarContrasena('corta1'), isNotNull);
    expect(validarContrasena('sololetraslarga'), isNotNull);
    expect(validarContrasena('clave segura 2026'), isNull);
  });

  test('perfil en el formato del servidor', () {
    final p = PerfilDeportista(fechaNacimiento: DateTime(2000, 5, 1), sexo: 'F', estaturaCm: 162, club: ' ');
    expect(p.aJson(), {'birth_date': '2000-05-01', 'sex': 'F', 'height_cm': 162.0, 'modality': 'raw'});
  });

  test('por internet se envían fotogramas livianos; en la Wi-Fi se respeta lo configurado', () {
    final wifi = AjustesConexion(host: '192.168.1.5', calidadJpeg: 70);
    expect(wifi.calidadJpegEfectiva, 70);
    expect(wifi.presetResolucion, ResolutionPreset.medium);
    final internet = AjustesConexion(host: 'laptop.red.ts.net', puerto: 443, seguro: true, calidadJpeg: 70);
    expect(internet.calidadJpegEfectiva, AjustesConexion.calidadJpegInternet);
    expect(internet.presetResolucion, ResolutionPreset.low);
  });

  test('por internet se permiten 3 fotogramas en vuelo; en la Wi-Fi, 1', () {
    final wifi = ClienteStream(ajustes: AjustesConexion(host: '192.168.1.5'), ejercicio: 'squat', camara: 'side');
    final internet = ClienteStream(
        ajustes: AjustesConexion(host: 'laptop.red.ts.net', puerto: 443, seguro: true),
        ejercicio: 'squat',
        camara: 'side');
    expect(wifi.maximoEnVuelo, 1);
    expect(internet.maximoEnVuelo, 3);
    expect(internet.puedeEnviar, isFalse, reason: 'sin sesión lista no se envía');
    wifi.dispose();
    internet.dispose();
  });
}
