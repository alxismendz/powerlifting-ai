/// Busca en GitHub si hay una versión nueva de la app Android.
///
/// Lee las publicaciones (releases) del repositorio público y elige la más
/// nueva cuya etiqueta empiece por `android-v` y que traiga un archivo .apk.
/// No necesita cuenta ni token: la API pública de GitHub permite 60
/// consultas por hora desde cada conexión, y la app consulta una vez al abrirse.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'version_app.dart';

/// Repositorio donde se publican las versiones de la app.
const String repositorioActualizaciones = 'alxismendz/powerlifting-ai';

/// Una versión publicada que se puede descargar.
class ActualizacionDisponible {
  const ActualizacionDisponible({
    required this.version,
    required this.etiqueta,
    required this.urlApk,
    required this.bytes,
    required this.notas,
    this.sha256,
  });

  final VersionApp version;
  final String etiqueta;
  final Uri urlApk;

  /// Tamaño del APK en bytes (0 si GitHub no lo informa).
  final int bytes;
  final String notas;

  /// Huella SHA-256 del APK en hexadecimal (minúsculas), si GitHub la informa.
  final String? sha256;

  String get megas => (bytes / (1024 * 1024)).toStringAsFixed(0);
}

/// Obtiene el JSON de una URL (inyectable para las pruebas).
typedef ObtenerJson = Future<Object?> Function(Uri url);

class BuscadorActualizacion {
  BuscadorActualizacion({ObtenerJson? obtener, this.repositorio = repositorioActualizaciones})
      : _obtener = obtener ?? _obtenerJsonHttp;

  final ObtenerJson _obtener;
  final String repositorio;

  /// Devuelve la versión publicada más nueva que [actual], o null si la app
  /// ya está al día. Lanza una excepción si no se pudo consultar GitHub.
  Future<ActualizacionDisponible?> buscar(VersionApp actual) async {
    final url = Uri.https('api.github.com', '/repos/$repositorio/releases', {'per_page': '20'});
    final mejor = elegirMasNueva(await _obtener(url));
    if (mejor == null || !mejor.version.esMasNuevaQue(actual)) return null;
    return mejor;
  }

  /// Entre las publicaciones de GitHub, la versión Android más nueva con APK.
  static ActualizacionDisponible? elegirMasNueva(Object? json) {
    if (json is! List) return null;
    ActualizacionDisponible? mejor;
    for (final r in json.whereType<Map>()) {
      if (r['draft'] == true || r['prerelease'] == true) continue;
      final etiqueta = '${r['tag_name'] ?? ''}';
      if (!etiqueta.startsWith(VersionApp.prefijoEtiqueta)) continue;
      final version = VersionApp.leer(etiqueta);
      if (version == null) continue;
      final apk = (r['assets'] as List? ?? const [])
          .whereType<Map>()
          .where((a) => '${a['name']}'.toLowerCase().endsWith('.apk'))
          .firstOrNull;
      if (apk == null) continue;
      final url = Uri.tryParse('${apk['browser_download_url'] ?? ''}');
      if (url == null || url.scheme != 'https') continue;
      final digest = '${apk['digest'] ?? ''}';
      final candidata = ActualizacionDisponible(
        version: version,
        etiqueta: etiqueta,
        urlApk: url,
        bytes: (apk['size'] as num?)?.toInt() ?? 0,
        notas: '${r['body'] ?? ''}'.trim(),
        sha256: digest.startsWith('sha256:') ? digest.substring(7).toLowerCase() : null,
      );
      if (mejor == null || candidata.version.esMasNuevaQue(mejor.version)) mejor = candidata;
    }
    return mejor;
  }
}

Future<Object?> _obtenerJsonHttp(Uri url) async {
  final cliente = HttpClient()..connectionTimeout = const Duration(seconds: 10);
  try {
    final pedido = await cliente.getUrl(url);
    pedido.headers
      ..set(HttpHeaders.acceptHeader, 'application/vnd.github+json')
      ..set(HttpHeaders.userAgentHeader, 'powerlifting-ai-movil');
    final respuesta = await pedido.close().timeout(const Duration(seconds: 15));
    final texto = await respuesta.transform(utf8.decoder).join();
    if (respuesta.statusCode != 200) {
      throw HttpException('GitHub respondió ${respuesta.statusCode}', uri: url);
    }
    return jsonDecode(texto);
  } finally {
    cliente.close(force: true);
  }
}

/// Descarga el APK en [destino], informando el avance (0..1, o null si no se
/// conoce el tamaño). Borra el archivo si la descarga falla o se cancela.
Future<File> descargarApk(
  Uri url,
  File destino, {
  void Function(double? avance)? alAvanzar,
  bool Function()? cancelada,
}) async {
  final cliente = HttpClient()..connectionTimeout = const Duration(seconds: 15);
  IOSink? salida;
  try {
    final pedido = await cliente.getUrl(url);
    pedido.headers.set(HttpHeaders.userAgentHeader, 'powerlifting-ai-movil');
    final respuesta = await pedido.close();
    if (respuesta.statusCode != 200) {
      throw HttpException('La descarga respondió ${respuesta.statusCode}', uri: url);
    }
    final total = respuesta.contentLength;
    var recibidos = 0;
    await destino.parent.create(recursive: true);
    salida = destino.openWrite();
    await for (final bloque in respuesta.timeout(const Duration(seconds: 30))) {
      if (cancelada?.call() == true) throw const DescargaCancelada();
      salida.add(bloque);
      recibidos += bloque.length;
      alAvanzar?.call(total > 0 ? recibidos / total : null);
    }
    await salida.close();
    salida = null;
    if (total > 0 && recibidos != total) {
      throw const HttpException('La descarga quedó incompleta');
    }
    return destino;
  } catch (_) {
    await salida?.close();
    if (await destino.exists()) await destino.delete();
    rethrow;
  } finally {
    cliente.close(force: true);
  }
}

class DescargaCancelada implements Exception {
  const DescargaCancelada();
  @override
  String toString() => 'Descarga cancelada';
}
