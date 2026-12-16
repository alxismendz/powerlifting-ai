/// Puente con Android para instalar una versión descargada de la app.
///
/// El lado nativo está en MainActivity.kt (canal "powerlifting_ai/actualizacion").
library;

import 'dart:io';

import 'package:flutter/services.dart';

import 'version_app.dart';

/// Lo que respondió Android al pedir instalar el APK.
enum ResultadoInstalacion {
  /// Se abrió el instalador de Android; la persona confirma allí.
  instaladorAbierto,

  /// Falta el permiso "Instalar apps desconocidas" para esta app; se abrió
  /// la pantalla de Ajustes donde se activa.
  faltaPermiso,
}

/// Revisión del APK descargado antes de instalarlo.
class RevisionApk {
  const RevisionApk({required this.mismoPaquete, required this.mismaFirma, required this.codigoVersion});

  /// El APK es de esta misma app.
  final bool mismoPaquete;

  /// Firmado con la misma clave que la app instalada. Si no, Android
  /// rechaza la actualización y hay que desinstalar y volver a instalar.
  final bool mismaFirma;

  /// versionCode del APK descargado.
  final int codigoVersion;
}

class InstaladorAndroid {
  const InstaladorAndroid();

  static const MethodChannel _canal = MethodChannel('powerlifting_ai/actualizacion');

  /// Versión instalada (versionName + versionCode).
  Future<VersionApp> versionInstalada() async {
    final r = await _canal.invokeMapMethod<String, Object?>('versionInstalada');
    final v = VersionApp.leer('${r?['nombre'] ?? '0.0.0'}') ?? const VersionApp([0, 0, 0]);
    return VersionApp(v.partes, (r?['codigo'] as num?)?.toInt());
  }

  /// Carpeta privada donde se guarda el APK descargado.
  Future<Directory> carpetaDescargas() async {
    final ruta = await _canal.invokeMethod<String>('carpetaDescargas');
    return Directory(ruta!);
  }

  /// SHA-256 del archivo, en hexadecimal minúsculas.
  Future<String> sha256(File apk) async =>
      (await _canal.invokeMethod<String>('sha256', {'ruta': apk.path}))!.toLowerCase();

  Future<RevisionApk> revisar(File apk) async {
    final r = await _canal.invokeMapMethod<String, Object?>('revisarApk', {'ruta': apk.path});
    return RevisionApk(
      mismoPaquete: r?['mismoPaquete'] == true,
      mismaFirma: r?['mismaFirma'] == true,
      codigoVersion: (r?['codigoVersion'] as num?)?.toInt() ?? 0,
    );
  }

  Future<ResultadoInstalacion> instalar(File apk) async {
    final r = await _canal.invokeMethod<String>('instalar', {'ruta': apk.path});
    return r == 'permiso' ? ResultadoInstalacion.faltaPermiso : ResultadoInstalacion.instaladorAbierto;
  }
}
