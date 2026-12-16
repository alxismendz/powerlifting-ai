/// Aviso "Hay una versión nueva" y descarga + instalación desde la app.
///
/// Al abrirse, la app consulta GitHub. Si hay una versión más nueva muestra
/// este aviso; con "Actualizar" descarga el APK, comprueba que sea de esta
/// app y con la misma firma, y abre el instalador de Android, donde la
/// persona confirma (Android no permite instalar sin esa confirmación).
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../tema/paleta.dart';
import 'buscador_actualizacion.dart';
import 'instalador_android.dart';
import 'version_app.dart';

/// Busca una versión nueva y, si la hay, muestra el aviso.
///
/// Con [avisarSiAlDia] (botón "Buscar actualizaciones") también informa
/// cuando la app ya está al día o no se pudo consultar; al abrir la app
/// (por defecto) los fallos se ignoran en silencio.
Future<void> buscarYAvisarActualizacion(BuildContext context, {bool avisarSiAlDia = false}) async {
  if (!Platform.isAndroid) return;
  const instalador = InstaladorAndroid();
  final mensajero = ScaffoldMessenger.maybeOf(context);
  try {
    final actual = await instalador.versionInstalada();
    final nueva = await BuscadorActualizacion().buscar(actual);
    if (!context.mounted) return;
    if (nueva == null) {
      if (avisarSiAlDia) {
        mensajero?.showSnackBar(SnackBar(content: Text('La app está al día (versión ${actual.nombre}).')));
      }
      return;
    }
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => DialogoActualizacion(actual: actual, nueva: nueva, instalador: instalador),
    );
  } catch (_) {
    if (avisarSiAlDia) {
      mensajero?.showSnackBar(const SnackBar(
          content: Text('No se pudo revisar si hay actualizaciones. Revisa tu conexión a internet.')));
    }
  }
}

enum _Etapa { aviso, descargando, revisando, permiso, listo, error }

class DialogoActualizacion extends StatefulWidget {
  const DialogoActualizacion({super.key, required this.actual, required this.nueva, required this.instalador});

  final VersionApp actual;
  final ActualizacionDisponible nueva;
  final InstaladorAndroid instalador;

  @override
  State<DialogoActualizacion> createState() => _DialogoActualizacionState();
}

class _DialogoActualizacionState extends State<DialogoActualizacion> with WidgetsBindingObserver {
  _Etapa _etapa = _Etapa.aviso;
  double? _avance;
  String _error = '';
  bool _reintentable = true;
  bool _cancelada = false;
  File? _apk;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cancelada = true;
    super.dispose();
  }

  /// Al volver de Ajustes con el permiso activado, se reintenta solo.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _etapa == _Etapa.permiso) _instalar();
  }

  Future<void> _actualizar() async {
    setState(() {
      _etapa = _Etapa.descargando;
      _avance = 0;
      _cancelada = false;
    });
    try {
      final carpeta = await widget.instalador.carpetaDescargas();
      final apk = await descargarApk(
        widget.nueva.urlApk,
        File('${carpeta.path}/powerlifting-ai-${widget.nueva.version.nombre}.apk'),
        alAvanzar: (a) {
          if (mounted) setState(() => _avance = a);
        },
        cancelada: () => _cancelada,
      );
      if (!mounted) return;
      setState(() => _etapa = _Etapa.revisando);
      final esperado = widget.nueva.sha256;
      if (esperado != null && await widget.instalador.sha256(apk) != esperado) {
        await apk.delete();
        return _fallar('El archivo descargado no coincide con el publicado. Inténtalo de nuevo.');
      }
      final revision = await widget.instalador.revisar(apk);
      if (!revision.mismoPaquete) {
        await apk.delete();
        return _fallar('El archivo publicado no es esta app. No se instaló nada.', reintentable: false);
      }
      if (!revision.mismaFirma) {
        await apk.delete();
        return _fallar('Esta versión está firmada con otra clave y Android no deja instalarla encima. '
            'Hay que desinstalar la app y volver a instalarla una vez desde la página de GitHub. '
            'Tus sesiones guardadas en el servidor no se pierden.',
            reintentable: false);
      }
      final codigoActual = widget.actual.compilacion;
      if (codigoActual != null && revision.codigoVersion <= codigoActual) {
        await apk.delete();
        return _fallar('La versión publicada no es más nueva que la instalada '
            '(compilación ${revision.codigoVersion} frente a $codigoActual).',
            reintentable: false);
      }
      _apk = apk;
      await _instalar();
    } on DescargaCancelada {
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      _fallar('No se pudo descargar la actualización. Revisa tu conexión e inténtalo de nuevo.');
    }
  }

  Future<void> _instalar() async {
    final apk = _apk;
    if (apk == null) return;
    try {
      final r = await widget.instalador.instalar(apk);
      if (!mounted) return;
      setState(() => _etapa = r == ResultadoInstalacion.faltaPermiso ? _Etapa.permiso : _Etapa.listo);
    } catch (e) {
      _fallar('Android no pudo abrir el instalador.');
    }
  }

  void _fallar(String mensaje, {bool reintentable = true}) {
    if (!mounted) return;
    setState(() {
      _etapa = _Etapa.error;
      _error = mensaje;
      _reintentable = reintentable;
    });
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.nueva;
    final tamano = n.bytes > 0 ? ' (${n.megas} MB)' : '';
    final Widget contenido;
    final List<Widget> acciones;
    switch (_etapa) {
      case _Etapa.aviso:
        contenido = Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Tienes la versión ${widget.actual.nombre}. Ya está disponible la ${n.version.nombre}.'),
          const SizedBox(height: 10),
          Text('La descarga pesa$tamano. Mejor hazla con Wi-Fi.',
              style: const TextStyle(color: textoSecundario)),
          if (n.notas.isNotEmpty) ...[
            const SizedBox(height: 12),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 180),
              child: SingleChildScrollView(
                  child: Text(n.notas, style: const TextStyle(fontSize: 13, color: textoSecundario))),
            ),
          ],
        ]);
        acciones = [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Ahora no')),
          FilledButton(onPressed: _actualizar, child: const Text('Actualizar')),
        ];
      case _Etapa.descargando:
      case _Etapa.revisando:
        final pct = _avance == null ? '' : ' ${(_avance! * 100).round()} %';
        contenido = Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(_etapa == _Etapa.descargando ? 'Descargando$pct…' : 'Revisando el archivo…'),
          const SizedBox(height: 12),
          LinearProgressIndicator(value: _etapa == _Etapa.descargando ? _avance : null),
        ]);
        acciones = [
          if (_etapa == _Etapa.descargando)
            TextButton(onPressed: () => setState(() => _cancelada = true), child: const Text('Cancelar')),
        ];
      case _Etapa.permiso:
        contenido = const Text('Android pide permiso para instalar la actualización.\n\n'
            'En la pantalla que se abrió, activa «Permitir de esta fuente» y vuelve a la app.');
        acciones = [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancelar')),
          FilledButton(onPressed: _instalar, child: const Text('Instalar')),
        ];
      case _Etapa.listo:
        contenido = const Text('Confirma con «Instalar» en la ventana de Android. '
            'La app se cerrará y quedará actualizada.');
        acciones = [
          TextButton(onPressed: _instalar, child: const Text('Abrir de nuevo')),
          FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cerrar')),
        ];
      case _Etapa.error:
        contenido = Text(_error);
        acciones = [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cerrar')),
          if (_reintentable) FilledButton(onPressed: _apk == null ? _actualizar : _instalar, child: const Text('Reintentar')),
        ];
    }
    return PopScope(
      canPop: _etapa != _Etapa.descargando && _etapa != _Etapa.revisando,
      child: AlertDialog(
        title: const Text('Actualización disponible'),
        content: contenido,
        actions: acciones,
      ),
    );
  }
}
