/// Vista previa local: cámara y esqueleto detectado con Google ML Kit en el
/// teléfono, sin servidor.
///
/// Solo sirve para comprobar encuadre, iluminación y visibilidad del cuerpo
/// antes de una sesión. NO es una evaluación técnica: no calcula variables ni
/// aplica reglas. La evaluación oficial se hace únicamente en el backend.
library;

import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';

import '../modelos/detector_pose.dart';
import '../procesamiento/keypoints.dart';
import '../tema/paleta.dart';

class PantallaModoLocal extends StatefulWidget {
  const PantallaModoLocal({super.key});

  @override
  State<PantallaModoLocal> createState() => _PantallaModoLocalState();
}

class _PantallaModoLocalState extends State<PantallaModoLocal>
    with WidgetsBindingObserver {
  CameraController? _controladorCamara;
  DetectorPose? _detectorPose;
  List<CameraDescription> _camarasDisponibles = [];

  Map<PoseLandmarkType, PoseLandmark>? _ultimosKeypoints;
  Size _tamanioImagenAnalizada = Size.zero;
  InputImageRotation? _ultimaRotacion;

  // Cámara preferida por el usuario: trasera por defecto, para poder
  // alternar a la frontal y permitir grabación tipo "selfie".
  CameraLensDirection _direccionCamaraPreferida = CameraLensDirection.back;

  bool _procesandoFrame = false;
  bool _camaraActiva = false;
  String? _mensajeError;

  /// Solo se ofrece el botón de alternar cámara si el dispositivo tiene
  /// tanto cámara trasera como frontal disponibles.
  bool get _tieneAmbasCamaras =>
      _camarasDisponibles
          .any((c) => c.lensDirection == CameraLensDirection.back) &&
      _camarasDisponibles
          .any((c) => c.lensDirection == CameraLensDirection.front);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _cargarCamarasDisponibles();
  }

  /// Consulta las cámaras del dispositivo por adelantado, solo para poder
  /// decidir si se muestra el botón de alternar cámara. `_iniciarCamara()`
  /// vuelve a llamar `availableCameras()` de todas formas antes de abrir el
  /// stream, así que un fallo aquí no impide usar la app.
  Future<void> _cargarCamarasDisponibles() async {
    try {
      final camaras = await availableCameras();
      if (mounted) setState(() => _camarasDisponibles = camaras);
    } catch (_) {
      // Se ignora: el botón de alternar cámara simplemente no aparecerá.
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _detenerCamara();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState estado) {
    // Libera la cámara al pasar a segundo plano y la reinicia al volver,
    // siguiendo la práctica recomendada del paquete `camera`.
    if (estado == AppLifecycleState.inactive ||
        estado == AppLifecycleState.paused) {
      _detenerCamara();
    } else if (estado == AppLifecycleState.resumed && _camaraActiva) {
      _iniciarCamara();
    }
  }

  Future<void> _alternarCamara() async {
    if (_camaraActiva) {
      await _detenerCamara();
    } else {
      await _iniciarCamara();
    }
  }

  /// Cambia entre cámara frontal y trasera. Si la cámara está activa,
  /// reinicia el stream con la nueva cámara (siguiendo el mismo patrón de
  /// `_detenerCamara()` + `_iniciarCamara()` usado en el ciclo de vida de la
  /// app); si está detenida, solo actualiza la preferencia para el próximo
  /// inicio.
  Future<void> _cambiarDireccionCamara() async {
    setState(() {
      _direccionCamaraPreferida =
          _direccionCamaraPreferida == CameraLensDirection.back
              ? CameraLensDirection.front
              : CameraLensDirection.back;
    });
    if (_camaraActiva) {
      await _detenerCamara();
      await _iniciarCamara();
    }
  }

  Future<void> _iniciarCamara() async {
    setState(() => _mensajeError = null);
    try {
      _camarasDisponibles = await availableCameras();
      final camaraElegida = _camarasDisponibles.firstWhere(
        (c) => c.lensDirection == _direccionCamaraPreferida,
        orElse: () => _camarasDisponibles.first,
      );

      final controlador = CameraController(
        camaraElegida,
        ResolutionPreset.medium,
        enableAudio: false,
        // NV21 es el formato que espera `DetectorPose` en Android.
        imageFormatGroup: Platform.isIOS ? ImageFormatGroup.bgra8888 : ImageFormatGroup.nv21,
      );
      await controlador.initialize();

      _detectorPose = DetectorPose();
      _controladorCamara = controlador;

      await controlador.startImageStream(_procesarImagenCamara);

      setState(() => _camaraActiva = true);
    } catch (e) {
      setState(() {
        _mensajeError = 'No se pudo iniciar la cámara: $e';
        _camaraActiva = false;
      });
      await _detenerCamara();
    }
  }

  Future<void> _detenerCamara() async {
    final controlador = _controladorCamara;
    _controladorCamara = null;
    if (controlador != null) {
      if (controlador.value.isStreamingImages) {
        await controlador.stopImageStream();
      }
      await controlador.dispose();
    }

    final detector = _detectorPose;
    _detectorPose = null;
    await detector?.cerrar();

    if (mounted) {
      setState(() {
        _camaraActiva = false;
        _ultimosKeypoints = null;
        _ultimaRotacion = null;
      });
    }
  }

  Future<void> _procesarImagenCamara(CameraImage imagen) async {
    // Evita encolar frames si el anterior aún se está procesando: en un
    // dispositivo modesto, el detector puede ser más lento que la tasa de
    // frames de la cámara.
    if (_procesandoFrame ||
        _detectorPose == null ||
        _controladorCamara == null) {
      return;
    }
    _procesandoFrame = true;
    try {
      final camara = _controladorCamara!.description;
      final orientacionDispositivo =
          _controladorCamara!.value.deviceOrientation;

      final (poses, rotacion) = await _detectorPose!
          .procesarFrame(imagen, camara, orientacionDispositivo);

      final keypoints = poses.isNotEmpty ? extraerKeypoints(poses.first) : null;

      if (mounted) {
        setState(() {
          _ultimosKeypoints = keypoints;
          _tamanioImagenAnalizada =
              Size(imagen.width.toDouble(), imagen.height.toDouble());
          _ultimaRotacion = rotacion;
        });
      }
    } catch (e) {
      // Un fallo puntual al procesar un frame no debe detener la app; se
      // registra como mensaje de error visible y se sigue intentando con
      // el siguiente frame.
      if (mounted) {
        setState(() => _mensajeError = 'Error al analizar el frame: $e');
      }
    } finally {
      _procesandoFrame = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Vista previa de pose'),
        actions: [
          if (_tieneAmbasCamaras)
            IconButton(
              tooltip: 'Cambiar cámara',
              icon: const Icon(Icons.cameraswitch_outlined),
              onPressed: _cambiarDireccionCamara,
            ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
              decoration: BoxDecoration(
                color: superficieOscura,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFF2B3A4F)),
              ),
              child: const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline, color: textoSecundario, size: 19),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Modo de comprobación. Permite revisar el encuadre y la detección '
                      'de pose; no realiza una evaluación técnica.',
                      style: TextStyle(
                        color: textoSecundario,
                        fontSize: 12,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_mensajeError != null) _construirBannerError(),
          Expanded(
            child: Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: superficieOscura,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFF2B3A4F)),
              ),
              child: _construirVistaCamara(),
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
          decoration: const BoxDecoration(
            color: fondoOscuro,
            border: Border(top: BorderSide(color: Color(0xFF263449))),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _alternarCamara,
                  icon: Icon(_camaraActiva
                      ? Icons.stop_rounded
                      : Icons.videocam_outlined),
                  label:
                      Text(_camaraActiva ? 'Detener cámara' : 'Iniciar cámara'),
                  style: FilledButton.styleFrom(
                    backgroundColor:
                        _camaraActiva ? colorError : acentoInterfaz,
                    foregroundColor: const Color(0xFF07131D),
                  ),
                ),
              ),
              const SizedBox(height: 5),
              Text(
                _camaraActiva ? 'Detección local activa' : 'Cámara inactiva',
                style: const TextStyle(color: textoSecundario, fontSize: 11),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _construirBannerError() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: colorError.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: colorError.withValues(alpha: 0.35)),
        ),
        child: Row(
          children: [
            const Icon(Icons.error_outline, color: colorError, size: 19),
            const SizedBox(width: 9),
            Expanded(
              child: Text(
                _mensajeError!,
                style: const TextStyle(color: Color(0xFFFFC7C5), fontSize: 12),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _construirVistaCamara() {
    final controlador = _controladorCamara;
    if (controlador == null || !controlador.value.isInitialized) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.camera_alt_outlined, size: 48, color: acentoInterfaz),
              SizedBox(height: 16),
              Text(
                'Cámara detenida',
                style: TextStyle(
                  color: textoPrincipal,
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
              SizedBox(height: 6),
              Text(
                'Inicia la cámara para comprobar el encuadre y visualizar los puntos de pose.',
                textAlign: TextAlign.center,
                style: TextStyle(
                    color: textoSecundario, fontSize: 13, height: 1.4),
              ),
            ],
          ),
        ),
      );
    }

    final esFrontal =
        controlador.description.lensDirection == CameraLensDirection.front;
    return Stack(
      fit: StackFit.expand,
      children: [
        CameraPreview(controlador),
        if (_ultimosKeypoints != null &&
            _tamanioImagenAnalizada != Size.zero &&
            _ultimaRotacion != null)
          CustomPaint(
            painter: PintorEsqueleto(
              keypoints: _ultimosKeypoints!,
              tamanioImagen: _tamanioImagenAnalizada,
              rotacion: _ultimaRotacion!,
              direccionCamara: controlador.description.lensDirection,
            ),
          ),
        Positioned(
          top: 12,
          left: 12,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              color: const Color(0xD9101827),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  esFrontal
                      ? Icons.camera_front_outlined
                      : Icons.camera_rear_outlined,
                  size: 15,
                  color: acentoInterfaz,
                ),
                const SizedBox(width: 6),
                Text(
                  esFrontal ? 'Frontal' : 'Trasera',
                  style: const TextStyle(
                    color: textoPrincipal,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
        Positioned(
          top: 12,
          right: 12,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
            decoration: BoxDecoration(
              color: const Color(0xD9101827),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.circle, color: acentoInterfaz, size: 8),
                SizedBox(width: 6),
                Text(
                  'LOCAL',
                  style: TextStyle(
                    color: textoPrincipal,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.5,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
