/// Conexión automática con el servidor del sistema, sin que el usuario tenga
/// que saber qué es una IP.
///
/// Orden de búsqueda (se detiene en el primero que responde):
/// 1. El último servidor que funcionó (guardado en el teléfono).
/// 2. Descubrimiento UDP (el servidor responde a ``POWERLIFTING_AI_DISCOVER``),
///    enviado a 255.255.255.255 y a la dirección de difusión de cada red local.
/// 3. Barrido de la subred /24 del teléfono buscando ``/api/v1/health`` en el
///    puerto habitual, por si el router bloquea la difusión.
///
/// Solo se acepta un equipo cuya respuesta de salud tenga la forma de la del
/// sistema (campo ``model``), para no conectarse a otro servicio.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'cliente_api.dart';

/// Cómo se encontró el servidor (para diagnóstico).
enum ViaConexion { guardado, descubrimiento, barrido }

class ServidorConectado {
  final String host;
  final int puerto;
  final ViaConexion via;
  final Map<String, dynamic> salud;
  const ServidorConectado(this.host, this.puerto, this.via, this.salud);

  bool get modeloListo => (salud['model'] as Map?)?['ready'] == true;
}

/// Devuelve la salud del servidor si responde como el sistema; si no, null.
typedef Sondeo = Future<Map<String, dynamic>?> Function(String host, int puerto, Duration espera);

/// Busca servidores por UDP en las direcciones de difusión indicadas.
typedef Descubridor = Future<ServidorEncontrado?> Function(List<String> difusiones);

/// IPv4 privadas del teléfono (p. ej. la de la Wi-Fi).
typedef IpsLocales = Future<List<String>> Function();

Future<Map<String, dynamic>?> sondeoHttp(String host, int puerto, Duration espera) async {
  final cliente = HttpClient()..connectionTimeout = espera;
  try {
    final peticion = await cliente
        .getUrl(Uri(scheme: 'http', host: host, port: puerto, path: '/api/v1/health'))
        .timeout(espera);
    final respuesta = await peticion.close().timeout(espera * 2);
    if (respuesta.statusCode != 200) return null;
    final cuerpo = await respuesta.transform(utf8.decoder).join().timeout(espera * 2);
    final datos = jsonDecode(cuerpo);
    if (datos is Map<String, dynamic> && datos['model'] is Map) return datos;
    return null;
  } catch (_) {
    return null;
  } finally {
    cliente.close(force: true);
  }
}

bool esIpPrivada(String ip) {
  final p = ip.split('.').map(int.tryParse).toList();
  if (p.length != 4 || p.any((x) => x == null)) return false;
  final a = p[0]!, b = p[1]!;
  return a == 10 || (a == 192 && b == 168) || (a == 172 && b >= 16 && b <= 31);
}

Future<List<String>> ipsLocalesDispositivo() async {
  try {
    final interfaces = await NetworkInterface.list(type: InternetAddressType.IPv4);
    // Primero la Wi-Fi (wlan), luego el resto.
    interfaces.sort((x, y) => (y.name.startsWith('wlan') ? 1 : 0) - (x.name.startsWith('wlan') ? 1 : 0));
    return [
      for (final i in interfaces)
        for (final d in i.addresses)
          if (!d.isLoopback && esIpPrivada(d.address)) d.address,
    ];
  } catch (_) {
    return const [];
  }
}

/// "192.168.1.37" → "192.168.1.255" (se asume /24, lo habitual en una casa).
String difusionDe(String ip) => '${ip.substring(0, ip.lastIndexOf('.'))}.255';

/// Candidatos del barrido /24, empezando por los más cercanos a la IP propia.
List<String> candidatosSubred(String ipPropia) {
  final prefijo = ipPropia.substring(0, ipPropia.lastIndexOf('.'));
  final propio = int.parse(ipPropia.substring(ipPropia.lastIndexOf('.') + 1));
  final hosts = [for (var h = 1; h <= 254; h++) if (h != propio) h]
    ..sort((a, b) => (a - propio).abs().compareTo((b - propio).abs()));
  return [for (final h in hosts) '$prefijo.$h'];
}

class ConectorAutomatico {
  final Sondeo sondeo;
  final Descubridor descubrir;
  final IpsLocales ipsLocales;
  final int puertoPorDefecto;
  final int paralelo;

  ConectorAutomatico({
    Sondeo? sondeo,
    Descubridor? descubrir,
    IpsLocales? ipsLocales,
    this.puertoPorDefecto = 8000,
    this.paralelo = 32,
  })  : sondeo = sondeo ?? sondeoHttp,
        descubrir = descubrir ?? ((d) => buscarServidor(difusionesExtra: d)),
        ipsLocales = ipsLocales ?? ipsLocalesDispositivo;

  /// Intenta conectar. [alAvanzar] recibe un texto de estado para la pantalla.
  Future<ServidorConectado?> conectar({
    String ultimoHost = '',
    int ultimoPuerto = 8000,
    void Function(String)? alAvanzar,
  }) async {
    // 1. Último servidor conocido.
    if (ultimoHost.isNotEmpty) {
      alAvanzar?.call('Conectando con el sistema...');
      final s = await sondeo(ultimoHost, ultimoPuerto, const Duration(seconds: 2));
      if (s != null) return ServidorConectado(ultimoHost, ultimoPuerto, ViaConexion.guardado, s);
    }
    final ips = await ipsLocales();
    // 2. Descubrimiento UDP.
    alAvanzar?.call('Buscando el sistema en la red Wi-Fi...');
    final encontrado = await descubrir([for (final ip in ips) difusionDe(ip)]);
    if (encontrado != null) {
      final s = await sondeo(encontrado.host, encontrado.puerto, const Duration(seconds: 2));
      if (s != null) {
        return ServidorConectado(encontrado.host, encontrado.puerto, ViaConexion.descubrimiento, s);
      }
    }
    // 3. Barrido de la subred.
    for (final ip in ips) {
      alAvanzar?.call('Buscando el sistema en la red Wi-Fi...');
      final r = await _barrer(candidatosSubred(ip));
      if (r != null) return r;
    }
    return null;
  }

  Future<ServidorConectado?> _barrer(List<String> candidatos) async {
    for (var i = 0; i < candidatos.length; i += paralelo) {
      final lote = candidatos.sublist(i, (i + paralelo).clamp(0, candidatos.length));
      final respuestas = await Future.wait([
        for (final h in lote) sondeo(h, puertoPorDefecto, const Duration(milliseconds: 600)),
      ]);
      for (var j = 0; j < lote.length; j++) {
        final s = respuestas[j];
        if (s != null) return ServidorConectado(lote[j], puertoPorDefecto, ViaConexion.barrido, s);
      }
    }
    return null;
  }
}
