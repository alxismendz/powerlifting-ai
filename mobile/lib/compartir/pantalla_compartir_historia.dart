/// "Compartir historia": arma una imagen o un video vertical con el resumen
/// del progreso y abre el menú Compartir de Android (Instagram, WhatsApp,
/// Facebook, TikTok…). Complemento fuera del alcance de la tesis.
///
/// Todo se hace en el teléfono: la imagen se dibuja con Flutter y el video se
/// arma con Media3 (canal nativo "powerlifting_ai/historia"). No se sube nada
/// al servidor.
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:share_plus/share_plus.dart';

import '../modelos/informe_progreso.dart';
import '../tema/paleta.dart';
import 'datos_historia.dart';
import 'tarjeta_historia.dart';

/// Duración máxima del video de la historia.
const Duration duracionMaximaVideo = Duration(seconds: 15);

const MethodChannel _canalHistoria = MethodChannel('powerlifting_ai/historia');

class PantallaCompartirHistoria extends StatefulWidget {
  final InformeProgreso informe;
  final String ejercicio;
  const PantallaCompartirHistoria({super.key, required this.informe, required this.ejercicio});

  @override
  State<PantallaCompartirHistoria> createState() => _PantallaCompartirHistoriaState();
}

class _PantallaCompartirHistoriaState extends State<PantallaCompartirHistoria> {
  final _clave = GlobalKey();
  final _selector = ImagePicker();
  late final _disponibles = partesDisponibles(widget.informe, widget.ejercicio);
  late bool _tecnica = _disponibles.tecnica;
  late bool _pesos = _disponibles.pesos;
  TipoFondo _fondo = TipoFondo.color;
  File? _foto;
  File? _video;
  String? _ocupado;

  DatosHistoria get _datos =>
      construirDatosHistoria(widget.informe, widget.ejercicio, tecnica: _tecnica, pesos: _pesos);

  Future<void> _elegir(TipoFondo tipo) async {
    if (tipo == TipoFondo.color) {
      setState(() => _fondo = TipoFondo.color);
      return;
    }
    final origen = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (_) => SafeArea(
        child: Wrap(children: [
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: Text(tipo == TipoFondo.foto ? 'Elegir foto de la galería' : 'Elegir video de la galería'),
            onTap: () => Navigator.pop(context, ImageSource.gallery),
          ),
          ListTile(
            leading: Icon(tipo == TipoFondo.foto ? Icons.photo_camera_outlined : Icons.videocam_outlined),
            title: Text(tipo == TipoFondo.foto ? 'Tomar foto' : 'Grabar video (hasta 15 s)'),
            onTap: () => Navigator.pop(context, ImageSource.camera),
          ),
        ]),
      ),
    );
    if (origen == null) return;
    try {
      if (tipo == TipoFondo.foto) {
        final x = await _selector.pickImage(source: origen, maxWidth: 1440, maxHeight: 2560, imageQuality: 90);
        if (x == null) return;
        final f = File(x.path);
        if (mounted) await precacheImage(FileImage(f), context);
        setState(() {
          _foto = f;
          _fondo = TipoFondo.foto;
        });
      } else {
        final x = await _selector.pickVideo(source: origen, maxDuration: duracionMaximaVideo);
        if (x == null) return;
        setState(() {
          _video = File(x.path);
          _fondo = TipoFondo.video;
        });
      }
    } on PlatformException catch (e) {
      _aviso('No se pudo abrir: ${e.message ?? e.code}');
    }
  }

  void _aviso(String texto) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texto)));
  }

  Future<File> _capturar(Directory dir) async {
    final limite = _clave.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final imagen = await limite.toImage(pixelRatio: escalaExportacion);
    final png = await imagen.toByteData(format: ui.ImageByteFormat.png);
    imagen.dispose();
    final f = File('${dir.path}/historia.png');
    await f.writeAsBytes(png!.buffer.asUint8List(), flush: true);
    return f;
  }

  Future<void> _compartir() async {
    setState(() => _ocupado = 'Preparando la imagen…');
    try {
      final dir = await Directory.systemTemp.createTemp('historia');
      final png = await _capturar(dir);
      XFile archivo;
      if (_fondo == TipoFondo.video) {
        setState(() => _ocupado = 'Armando el video…');
        final salida = await _canalHistoria.invokeMethod<String>('componerVideo', {
          'video': _video!.path,
          'superposicion': png.path,
          'salida': '${dir.path}/historia.mp4',
          'maxMs': duracionMaximaVideo.inMilliseconds,
        });
        archivo = XFile(salida!, mimeType: 'video/mp4');
      } else {
        archivo = XFile(png.path, mimeType: 'image/png');
      }
      await SharePlus.instance.share(ShareParams(
        files: [archivo],
        text: 'Mi progreso en ${_datos.ejercicio} con Powerlifting AI',
      ));
    } on PlatformException catch (e) {
      _aviso('No se pudo compartir: ${e.message ?? e.code}');
    } catch (e) {
      _aviso('No se pudo compartir: $e');
    } finally {
      if (mounted) setState(() => _ocupado = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final datos = _datos;
    return Scaffold(
      appBar: AppBar(title: const Text('Compartir historia')),
      body: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Wrap(spacing: 8, children: [
                FilterChip(
                  label: const Text('Técnica'),
                  selected: _tecnica,
                  onSelected: _disponibles.tecnica ? (v) => setState(() => _tecnica = v) : null,
                ),
                FilterChip(
                  label: const Text('Pesos'),
                  selected: _pesos,
                  onSelected: _disponibles.pesos ? (v) => setState(() => _pesos = v) : null,
                ),
              ]),
              const SizedBox(height: 4),
              Wrap(spacing: 8, children: [
                for (final (tipo, texto, icono) in [
                  (TipoFondo.color, 'Sin foto', Icons.format_color_fill),
                  (TipoFondo.foto, 'Foto', Icons.photo_outlined),
                  (TipoFondo.video, 'Video', Icons.videocam_outlined),
                ])
                  ChoiceChip(
                    avatar: Icon(icono, size: 18),
                    label: Text(texto),
                    selected: _fondo == tipo,
                    onSelected: _ocupado != null ? null : (_) => _elegir(tipo),
                  ),
              ]),
            ]),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Center(
                child: AspectRatio(
                  aspectRatio: anchoHistoria / altoHistoria,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: FittedBox(
                      child: Stack(children: [
                        if (_fondo == TipoFondo.video) _FondoVideo(nombre: _video?.path.split('/').last),
                        RepaintBoundary(
                          key: _clave,
                          child: TarjetaHistoria(datos: datos, fondo: _fondo, foto: _foto),
                        ),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (datos.vacia)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: Text('Elige al menos Técnica o Pesos.', style: TextStyle(color: colorAdvertencia)),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _ocupado != null || datos.vacia ? null : _compartir,
                icon: _ocupado != null
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.ios_share),
                label: Text(_ocupado ?? 'Compartir'),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

/// En la vista previa, el video no se reproduce: se indica que irá detrás.
class _FondoVideo extends StatelessWidget {
  final String? nombre;
  const _FondoVideo({this.nombre});

  @override
  Widget build(BuildContext context) => Container(
        width: anchoHistoria,
        height: altoHistoria,
        color: superficieElevada,
        alignment: const Alignment(0, -0.45),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.videocam, size: 48, color: textoSecundario),
          const SizedBox(height: 6),
          Text(nombre ?? 'Video', style: const TextStyle(color: textoSecundario, fontSize: 11)),
          Text('Se usan los primeros ${duracionMaximaVideo.inSeconds} s, en vertical',
              style: const TextStyle(color: textoSecundario, fontSize: 11)),
        ]),
      );
}
