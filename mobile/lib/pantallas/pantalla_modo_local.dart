/// Pantalla principal: selección de ejercicio, control de la cámara y
/// superposición del esqueleto detectado en tiempo real.
///
/// Equivalente móvil de `interfaz/ventana_principal.py` en la versión de
/// escritorio.
library;

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';

import '../ejercicios/analizador_base.dart';
import '../ejercicios/peso_muerto/analizador_peso_muerto.dart';
import '../ejercicios/press_banca/analizador_press_banca.dart';
import '../ejercicios/sentadilla/analizador_sentadilla.dart';
import '../modelos/detector_pose.dart';
import '../procesamiento/keypoints.dart';
import '../tema/paleta.dart';
import 'pantalla_resultados.dart';

/// Ejercicios disponibles y su analizador correspondiente. Se construye una
/// única vez; cada analizador es un objeto sencillo sin estado de cámara.
final List<AnalizadorEjercicio> _analizadoresDisponibles = [
  AnalizadorSentadilla(),
  AnalizadorPressBanca(),
  AnalizadorPesoMuerto(),
];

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

  AnalizadorEjercicio _analizadorSeleccionado = _analizadoresDisponibles.first;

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
      _camarasDisponibles.any((c) => c.lensDirection == CameraLensDirection.back) &&
      _camarasDisponibles.any((c) => c.lensDirection == CameraLensDirection.front);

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
    if (estado == AppLifecycleState.inactive || estado == AppLifecycleState.paused) {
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
      _direccionCamaraPreferida = _direccionCamaraPreferida == CameraLensDirection.back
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
        imageFormatGroup: ImageFormatGroup.nv21,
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
    if (_procesandoFrame || _detectorPose == null || _controladorCamara == null) {
      return;
    }
    _procesandoFrame = true;
    try {
      final camara = _controladorCamara!.description;
      final orientacionDispositivo = _controladorCamara!.value.deviceOrientation;

      final (poses, rotacion) =
          await _detectorPose!.procesarFrame(imagen, camara, orientacionDispositivo);

      final keypoints = poses.isNotEmpty ? extraerKeypoints(poses.first) : null;

      if (mounted) {
        setState(() {
          _ultimosKeypoints = keypoints;
          _tamanioImagenAnalizada = Size(imagen.width.toDouble(), imagen.height.toDouble());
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

  void _verResultados() {
    final keypoints = _ultimosKeypoints;
    if (keypoints == null) return;
    final resultado = _analizadorSeleccionado.analizar(keypoints);
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PantallaResultados(
          nombreEjercicio: _analizadorSeleccionado.nombre,
          resultado: resultado,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 64,
        flexibleSpace: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [azulProfundo, turquesaOscuro],
            ),
          ),
        ),
        title: const Row(
          children: [
            Icon(Icons.fitness_center, color: Colors.white),
            SizedBox(width: 10),
            Text(
              'Modo local (ML Kit)',
              style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
            ),
          ],
        ),
        actions: [
          if (_tieneAmbasCamaras)
            IconButton(
              icon: const Icon(Icons.cameraswitch, color: Colors.white),
              tooltip: 'Cambiar entre cámara frontal y trasera',
              onPressed: _cambiarDireccionCamara,
            ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(
        children: [
          _construirSelectorEjercicio(),
          if (_mensajeError != null) _construirBannerError(),
          Expanded(
            child: Container(
              margin: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: turquesaOscuro.withOpacity(0.7), width: 2),
                boxShadow: [
                  BoxShadow(
                    color: azulProfundo.withOpacity(0.45),
                    blurRadius: 14,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: _construirVistaCamara(),
            ),
          ),
        ],
      ),
      floatingActionButton: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          if (_camaraActiva && _ultimosKeypoints != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12.0),
              child: FloatingActionButton.extended(
                heroTag: 'resultados',
                onPressed: _verResultados,
                backgroundColor: turquesa,
                foregroundColor: Colors.black,
                icon: const Icon(Icons.assessment),
                label: const Text('Analizar'),
              ),
            ),
          FloatingActionButton(
            heroTag: 'camara',
            onPressed: _alternarCamara,
            backgroundColor: _camaraActiva ? const Color(0xFFFF5252) : azulPrincipal,
            foregroundColor: Colors.white,
            child: Icon(_camaraActiva ? Icons.stop : Icons.videocam),
          ),
        ],
      ),
    );
  }

  /// Fila horizontal de "chips" para elegir el ejercicio, con un ícono
  /// distinto por ejercicio. Reemplaza el menú desplegable anterior por
  /// algo más visual, sin cambiar la lógica de selección (sigue usando
  /// `_analizadorSeleccionado` y la lista `_analizadoresDisponibles`).
  Widget _construirSelectorEjercicio() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
      child: SizedBox(
        height: 42,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: _analizadoresDisponibles.length,
          separatorBuilder: (_, __) => const SizedBox(width: 8),
          itemBuilder: (context, indice) {
            final analizador = _analizadoresDisponibles[indice];
            final seleccionado = analizador == _analizadorSeleccionado;
            return ChoiceChip(
              avatar: Icon(
                _iconoEjercicio(analizador.nombre),
                size: 18,
                color: seleccionado ? Colors.black : turquesa,
              ),
              label: Text(analizador.nombre),
              selected: seleccionado,
              onSelected: (_) => setState(() => _analizadorSeleccionado = analizador),
            );
          },
        ),
      ),
    );
  }

  IconData _iconoEjercicio(String nombre) {
    switch (nombre) {
      case 'Sentadilla':
        return Icons.accessibility_new;
      case 'Press de banca':
        return Icons.fitness_center;
      case 'Peso muerto':
        return Icons.sports_gymnastics;
      default:
        return Icons.fitness_center;
    }
  }

  Widget _construirBannerError() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: const Color(0xFFFF5252).withOpacity(0.12),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFFF5252).withOpacity(0.4)),
        ),
        child: Row(
          children: [
            const Icon(Icons.error_outline, color: Color(0xFFFF5252)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(_mensajeError!, style: const TextStyle(color: Color(0xFFFFCDD2))),
            ),
          ],
        ),
      ),
    );
  }

  Widget _construirVistaCamara() {
    final controlador = _controladorCamara;
    if (controlador == null || !controlador.value.isInitialized) {
      return Container(
        color: superficieOscura,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.videocam_off, size: 56, color: turquesa.withOpacity(0.6)),
              const SizedBox(height: 12),
              const Text(
                'Cámara detenida',
                style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 4),
              const Text(
                'Pulsa el botón de la cámara para iniciar',
                style: TextStyle(color: Colors.white70, fontSize: 13),
              ),
            ],
          ),
        ),
      );
    }
    final esFrontal = controlador.description.lensDirection == CameraLensDirection.front;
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
          top: 10,
          left: 10,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: Colors.black.withOpacity(0.45),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  esFrontal ? Icons.camera_front : Icons.camera_rear,
                  size: 14,
                  color: turquesa,
                ),
                const SizedBox(width: 5),
                Text(
                  esFrontal ? 'Frontal' : 'Trasera',
                  style: const TextStyle(color: Colors.white, fontSize: 12),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
