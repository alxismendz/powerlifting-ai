import 'package:flutter_test/flutter_test.dart';
import 'package:powerlifting_ai_movil/red/cliente_api.dart';
import 'package:powerlifting_ai_movil/red/conexion_automatica.dart';

const _salud = {'status': 'ok', 'model': {'ready': true}};

ConectorAutomatico _conector({
  Set<String> responden = const {},
  ServidorEncontrado? udp,
  List<String> ips = const ['192.168.100.8'],
  List<String>? sondeados,
}) =>
    ConectorAutomatico(
      sondeo: (h, p, _) async {
        sondeados?.add('$h:$p');
        return responden.contains('$h:$p') ? Map<String, dynamic>.from(_salud) : null;
      },
      descubrir: (_) async => udp,
      ipsLocales: () async => ips,
    );

void main() {
  test('usa primero el último servidor guardado', () async {
    final s = await _conector(responden: {'192.168.100.178:8000'})
        .conectar(ultimoHost: '192.168.100.178');
    expect(s?.host, '192.168.100.178');
    expect(s?.via, ViaConexion.guardado);
  });

  test('si la IP cambió, la encuentra por descubrimiento UDP', () async {
    final s = await _conector(
      responden: {'192.168.100.199:8000'},
      udp: const ServidorEncontrado('192.168.100.199', 8000, 'laptop'),
    ).conectar(ultimoHost: '192.168.100.178');
    expect(s?.host, '192.168.100.199');
    expect(s?.via, ViaConexion.descubrimiento);
  });

  test('sin difusión UDP, barre la subred del teléfono', () async {
    final s = await _conector(responden: {'192.168.100.199:8000'}).conectar();
    expect(s?.host, '192.168.100.199');
    expect(s?.via, ViaConexion.barrido);
    expect(s?.modeloListo, isTrue);
  });

  test('sin servidor devuelve null y no sondea la propia IP', () async {
    final sondeados = <String>[];
    final s = await _conector(sondeados: sondeados).conectar();
    expect(s, isNull);
    expect(sondeados, hasLength(253));
    expect(sondeados, isNot(contains('192.168.100.8:8000')));
  });

  test('utilidades de red', () {
    expect(difusionDe('10.0.5.23'), '10.0.5.255');
    expect(esIpPrivada('192.168.1.2'), isTrue);
    expect(esIpPrivada('172.20.0.1'), isTrue);
    expect(esIpPrivada('8.8.8.8'), isFalse);
    expect(candidatosSubred('192.168.1.10').take(3), ['192.168.1.9', '192.168.1.11', '192.168.1.8']);
  });
}
