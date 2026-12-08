/// Ajustes de conexión con el servidor y de captura, guardados en el
/// teléfono para no tener que escribir la IP cada vez.
library;

import 'dart:io';
import 'dart:math';

import 'package:camera/camera.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Dirección de internet del servidor (Tailscale Funnel), fijada al compilar:
/// `flutter build apk --dart-define=URL_PUBLICA=https://<laptop>.<red>.ts.net`.
/// Vacía: la app solo busca el servidor en la red Wi-Fi.
const String urlPublicaCompilada = String.fromEnvironment('URL_PUBLICA');

class AjustesConexion {
  String host;
  int puerto;
  String token;

  /// `true` cuando la conexión actual es por internet (HTTPS/WSS).
  bool seguro;

  /// Dirección de internet del servidor; por defecto, la fijada al compilar.
  String urlPublica;

  /// Token de acceso del deportista (no se guarda aquí: lo aporta la sesión
  /// de la cuenta, que vive en el almacenamiento cifrado).
  String tokenCuenta = '';

  /// Resolución de captura: "low" (~320x240) o "medium" (~720x480).
  String resolucion;

  /// Calidad JPEG (1-100): menor calidad = menos datos por la red Wi-Fi.
  int calidadJpeg;

  /// Máximo de fotogramas por segundo enviados al servidor.
  int fpsMaximo;

  /// Corrección manual de rotación (0/90/180/270) por si un modelo de
  /// teléfono reporta la orientación de su sensor de forma distinta.
  int correccionRotacion;

  /// Identificador anónimo y persistente de este teléfono.
  String idDispositivo;

  /// Pide al servidor que guarde los puntos clave de la sesión (no las
  /// imágenes) para calibrar umbrales y validar el sistema. Solo debe
  /// activarse con el consentimiento informado del participante. El servidor
  /// además debe tener RECORD_LANDMARKS=true en su archivo .env.
  bool grabarLandmarks;

  AjustesConexion({
    this.host = '',
    this.puerto = 8000,
    this.token = '',
    this.seguro = false,
    this.urlPublica = urlPublicaCompilada,
    this.resolucion = 'medium',
    this.calidadJpeg = 70,
    this.fpsMaximo = 15,
    this.correccionRotacion = 0,
    this.idDispositivo = '',
    this.grabarLandmarks = false,
  });

  /// Por internet (datos móviles) se envían fotogramas más livianos: la
  /// subida del celular es mucho más lenta que la Wi-Fi local y, con un solo
  /// fotograma en vuelo, cada kilobyte de más baja los FPS. Experimental:
  /// se debe medir con sesiones reales antes de darlo por bueno.
  static const int calidadJpegInternet = 50;

  ResolutionPreset get presetResolucion =>
      (seguro || resolucion == 'low') ? ResolutionPreset.low : ResolutionPreset.medium;

  int get calidadJpegEfectiva =>
      seguro && calidadJpeg > calidadJpegInternet ? calidadJpegInternet : calidadJpeg;

  Uri get urlBase => Uri(scheme: seguro ? 'https' : 'http', host: host, port: puerto);

  /// El token de la cuenta tiene prioridad sobre el token compartido.
  String get tokenStream => tokenCuenta.isNotEmpty ? tokenCuenta : token;

  /// Con cuenta, el token viaja en la cabecera (ver [cabecerasStream]) para
  /// que no quede escrito en los registros del servidor ni del túnel.
  Uri get urlStream => Uri(
        scheme: seguro ? 'wss' : 'ws',
        host: host,
        port: puerto,
        path: '/ws/v1/stream',
        queryParameters: tokenCuenta.isEmpty && token.isNotEmpty ? {'token': token} : null,
      );

  Map<String, dynamic>? get cabecerasStream =>
      tokenCuenta.isEmpty ? null : {'Authorization': 'Bearer $tokenCuenta'};

  /// Dirección de internet válida (solo https), o `null`.
  Uri? get uriPublica {
    final u = Uri.tryParse(urlPublica.trim());
    return (u != null && u.scheme == 'https' && u.host.isNotEmpty) ? u : null;
  }

  /// Una dirección guardada vacía no anula la compilada en la app: las
  /// versiones anteriores (compiladas sin URL_PUBLICA) guardaban '' y, al
  /// actualizar con `adb install -r`, ese valor dejaba a la app sin la
  /// dirección de internet (fallaba con datos móviles).
  static String elegirUrlPublica(String? guardada, String compilada) {
    final g = guardada?.trim() ?? '';
    return g.isEmpty ? compilada : g;
  }

  static Future<AjustesConexion> cargar() async {
    final p = await SharedPreferences.getInstance();
    var id = p.getString('idDispositivo') ?? '';
    if (id.isEmpty) {
      final r = Random.secure();
      id = '${Platform.isIOS ? 'ios' : 'android'}-${List.generate(8, (_) => r.nextInt(16).toRadixString(16)).join()}';
      await p.setString('idDispositivo', id);
    }
    return AjustesConexion(
      host: p.getString('host') ?? '',
      puerto: p.getInt('puerto') ?? 8000,
      token: p.getString('token') ?? '',
      seguro: p.getBool('seguro') ?? false,
      urlPublica: elegirUrlPublica(p.getString('urlPublica'), urlPublicaCompilada),
      resolucion: p.getString('resolucion') ?? 'medium',
      calidadJpeg: p.getInt('calidadJpeg') ?? 70,
      fpsMaximo: p.getInt('fpsMaximo') ?? 15,
      correccionRotacion: p.getInt('correccionRotacion') ?? 0,
      idDispositivo: id,
      grabarLandmarks: p.getBool('grabarLandmarks') ?? false,
    );
  }

  Future<void> guardar() async {
    final p = await SharedPreferences.getInstance();
    await p.setString('host', host);
    await p.setInt('puerto', puerto);
    await p.setString('token', token);
    await p.setBool('seguro', seguro);
    await p.setString('urlPublica', urlPublica);
    await p.setString('resolucion', resolucion);
    await p.setInt('calidadJpeg', calidadJpeg);
    await p.setInt('fpsMaximo', fpsMaximo);
    await p.setInt('correccionRotacion', correccionRotacion);
    await p.setBool('grabarLandmarks', grabarLandmarks);
  }
}
