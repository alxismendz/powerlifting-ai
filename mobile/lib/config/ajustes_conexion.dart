/// Ajustes de conexión con el servidor y de captura, guardados en el
/// teléfono para no tener que escribir la IP cada vez.
library;

import 'dart:math';

import 'package:camera/camera.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AjustesConexion {
  String host;
  int puerto;
  String token;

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

  /// Sesión del deportista (POST /api/v1/auth/login). Vacío = sin sesión.
  String tokenDeportista;
  String usuarioDeportista;
  String nombreDeportista;

  bool get sesionIniciada => tokenDeportista.isNotEmpty;

  AjustesConexion({
    this.host = '',
    this.puerto = 8000,
    this.token = '',
    this.resolucion = 'medium',
    this.calidadJpeg = 70,
    this.fpsMaximo = 15,
    this.correccionRotacion = 0,
    this.idDispositivo = '',
    this.grabarLandmarks = false,
    this.tokenDeportista = '',
    this.usuarioDeportista = '',
    this.nombreDeportista = '',
  });

  /// Guarda o borra (valores vacíos) la sesión del deportista.
  Future<void> guardarDeportista(String token, String usuario, String nombre) async {
    tokenDeportista = token;
    usuarioDeportista = usuario;
    nombreDeportista = nombre;
    final p = await SharedPreferences.getInstance();
    await p.setString('tokenDeportista', token);
    await p.setString('usuarioDeportista', usuario);
    await p.setString('nombreDeportista', nombre);
  }

  ResolutionPreset get presetResolucion =>
      resolucion == 'low' ? ResolutionPreset.low : ResolutionPreset.medium;

  Uri get urlBase => Uri(scheme: 'http', host: host, port: puerto);

  Uri get urlStream => Uri(
        scheme: 'ws',
        host: host,
        port: puerto,
        path: '/ws/v1/stream',
        queryParameters: token.isEmpty ? null : {'token': token},
      );

  static Future<AjustesConexion> cargar() async {
    final p = await SharedPreferences.getInstance();
    var id = p.getString('idDispositivo') ?? '';
    if (id.isEmpty) {
      final r = Random.secure();
      id = 'android-${List.generate(8, (_) => r.nextInt(16).toRadixString(16)).join()}';
      await p.setString('idDispositivo', id);
    }
    return AjustesConexion(
      host: p.getString('host') ?? '',
      puerto: p.getInt('puerto') ?? 8000,
      token: p.getString('token') ?? '',
      resolucion: p.getString('resolucion') ?? 'medium',
      calidadJpeg: p.getInt('calidadJpeg') ?? 70,
      fpsMaximo: p.getInt('fpsMaximo') ?? 15,
      correccionRotacion: p.getInt('correccionRotacion') ?? 0,
      idDispositivo: id,
      grabarLandmarks: p.getBool('grabarLandmarks') ?? false,
      tokenDeportista: p.getString('tokenDeportista') ?? '',
      usuarioDeportista: p.getString('usuarioDeportista') ?? '',
      nombreDeportista: p.getString('nombreDeportista') ?? '',
    );
  }

  Future<void> guardar() async {
    final p = await SharedPreferences.getInstance();
    await p.setString('host', host);
    await p.setInt('puerto', puerto);
    await p.setString('token', token);
    await p.setString('resolucion', resolucion);
    await p.setInt('calidadJpeg', calidadJpeg);
    await p.setInt('fpsMaximo', fpsMaximo);
    await p.setInt('correccionRotacion', correccionRotacion);
    await p.setBool('grabarLandmarks', grabarLandmarks);
  }
}
