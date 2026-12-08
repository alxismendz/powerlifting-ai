import 'package:flutter_test/flutter_test.dart';
import 'package:powerlifting_ai_movil/config/ajustes_conexion.dart';
import 'package:powerlifting_ai_movil/red/cliente_api.dart';
import 'package:powerlifting_ai_movil/red/conexion_automatica.dart';

Map<String, dynamic> _salud({bool listo = true}) => {
      'status': 'ok',
      'model': {'ready': listo, 'detail': 'pose_landmarker_full.task'},
    };

void main() {
  test('usa la última dirección si sigue respondiendo, sin buscar', () async {
    var busquedas = 0;
    final c = ConectorAutomatico(
      probar: (h, p) async => h == '192.168.1.5' ? _salud() : throw Exception('sin respuesta'),
      buscar: () async {
        busquedas++;
        return null;
      },
    );
    final r = await c.conectar(hostGuardado: '192.168.1.5', puertoGuardado: 8000);
    expect(r.listo, isTrue);
    expect(r.host, '192.168.1.5');
    expect(busquedas, 0);
  });

  test('si la laptop cambió de IP, la encuentra en la Wi-Fi', () async {
    final c = ConectorAutomatico(
      probar: (h, p) async => h == '192.168.1.9' ? _salud() : throw Exception('sin respuesta'),
      buscar: () async => const ServidorEncontrado('192.168.1.9', 8000, 'laptop'),
    );
    final r = await c.conectar(hostGuardado: '192.168.1.5');
    expect(r.estado, EstadoServidor.conectado);
    expect(r.host, '192.168.1.9');
    expect(r.nombre, 'laptop');
  });

  test('sin dirección guardada busca directamente', () async {
    final c = ConectorAutomatico(
      probar: (h, p) async => _salud(),
      buscar: () async => const ServidorEncontrado('10.0.0.2', 8001, 'pc'),
    );
    final r = await c.conectar();
    expect((r.host, r.puerto), ('10.0.0.2', 8001));
  });

  test('nadie responde o la búsqueda falla: no encontrado', () async {
    final c = ConectorAutomatico(
      probar: (h, p) async => throw Exception('sin respuesta'),
      buscar: () async => throw Exception('sin red'),
    );
    final r = await c.conectar(hostGuardado: '192.168.1.5');
    expect(r.estado, EstadoServidor.noEncontrado);
    expect(r.listo, isFalse);
    expect(textoEstadoServidor(r), contains('Se sigue buscando'));
  });

  test('el servidor responde pero el modelo no está listo', () async {
    final c = ConectorAutomatico(
      probar: (h, p) async => _salud(listo: false),
      buscar: () async => null,
    );
    final r = await c.conectar(hostGuardado: '192.168.1.5');
    expect(r.estado, EstadoServidor.modeloNoListo);
    expect(r.listo, isFalse);
  });

  test('sigueConectado detecta que la dirección dejó de responder', () async {
    var arriba = true;
    final c = ConectorAutomatico(
      probar: (h, p) async => arriba ? _salud() : throw Exception('caído'),
      buscar: () async => null,
    );
    expect(await c.sigueConectado('192.168.1.5', 8000), isTrue);
    arriba = false;
    expect(await c.sigueConectado('192.168.1.5', 8000), isFalse);
    expect(await c.sigueConectado('', 8000), isFalse);
  });

  test('una dirección de internet guardada vacía no anula la de la app', () {
    const compilada = 'https://laptop.red.ts.net';
    expect(AjustesConexion.elegirUrlPublica(null, compilada), compilada);
    expect(AjustesConexion.elegirUrlPublica('', compilada), compilada);
    expect(AjustesConexion.elegirUrlPublica('  ', compilada), compilada);
    expect(AjustesConexion.elegirUrlPublica('https://otra.ts.net', compilada), 'https://otra.ts.net');
  });
}
