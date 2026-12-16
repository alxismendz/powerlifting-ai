/// Protocolo de comunicación con el servidor (versión 1).
/// Debe mantenerse sincronizado con `backend/app/api/protocol.py` y con
/// `docs/03_protocolo_comunicacion.md`.
library;

import 'dart:convert';
import 'dart:typed_data';

const int versionProtocolo = 1;

/// Ejercicios soportados: identificador del servidor -> nombre visible.
const Map<String, String> ejerciciosDisponibles = {
  'squat': 'Sentadilla',
  'bench_press': 'Press de banca',
  'deadlift': 'Peso muerto',
};

/// Vistas de la cámara respecto al deportista (campo `view` del mensaje
/// `start`, 2026-12-16): identificador del servidor -> nombre visible.
const Map<String, String> vistasDisponibles = {
  'lateral': 'De perfil',
  'frontal': 'De frente',
};

/// Vista que usa el servidor si el cliente no envía ninguna (la de siempre).
const Map<String, String> vistaPredeterminada = {
  'squat': 'lateral',
  'bench_press': 'frontal',
  'deadlift': 'lateral',
};

String vistaDe(String ejercicio, String? vista) => vista ?? vistaPredeterminada[ejercicio] ?? 'lateral';

/// Nombre del ejercicio con la vista, p. ej. "Sentadilla · De frente".
String nombreConVista(String ejercicio, String? vista) {
  final n = ejerciciosDisponibles[ejercicio] ?? ejercicio;
  final v = vistasDisponibles[vistaDe(ejercicio, vista)];
  return v == null ? n : '$n · $v';
}

/// Empaqueta un fotograma: [4 bytes longitud][encabezado JSON][JPEG].
Uint8List empaquetarFotograma({
  required int seq,
  required int ts,
  required int rotacion,
  required Uint8List jpeg,
  double? conversionMs,
  double? latenciaAnteriorMs,
  int? perdidosPorTiempo,
  int? descartadosCola,
}) {
  // conv_ms, rtt_ms, lost y stale son opcionales (diagnóstico); un servidor que no los
  // conozca los ignora, por eso no cambia la versión del protocolo.
  final encabezado = utf8.encode(jsonEncode({
    'seq': seq,
    'ts': ts,
    'rotation': rotacion,
    if (conversionMs != null) 'conv_ms': double.parse(conversionMs.toStringAsFixed(1)),
    if (latenciaAnteriorMs != null) 'rtt_ms': double.parse(latenciaAnteriorMs.toStringAsFixed(1)),
    // Contadores acumulados en el teléfono (diagnóstico): fotogramas sin
    // respuesta a tiempo y fotogramas convertidos que se descartaron sin enviar.
    if (perdidosPorTiempo != null) 'lost': perdidosPorTiempo,
    if (descartadosCola != null) 'stale': descartadosCola,
  }));
  final salida = BytesBuilder(copy: false);
  final longitud = ByteData(4)..setUint32(0, encabezado.length, Endian.big);
  salida.add(longitud.buffer.asUint8List());
  salida.add(encabezado);
  salida.add(jpeg);
  return salida.takeBytes();
}

class PuntoRemoto {
  final double x; // normalizado 0-1 respecto a la imagen ya girada
  final double y;
  final double confianza;
  final bool interpolado;
  const PuntoRemoto(this.x, this.y, this.confianza, this.interpolado);
}

class ResultadoPose {
  final int seq;
  /// Instante de captura del fotograma en el teléfono (ms), devuelto por el servidor.
  final int ts;
  final bool detectado;
  final Map<String, PuntoRemoto> puntos;
  final Map<String, double?> metricas;
  final String fase;
  /// Estado de la repetición en el servidor: esperando (espera inicial del
  /// contador), reposo, en_movimiento, zona_critica o bloqueo_final.
  final String estadoRepeticion;
  final int repeticiones;
  final bool conteoActivo;
  final List<String> retroalimentacion;
  final double tiempoInferenciaMs;
  final Map<String, dynamic>? repeticionCompletada;
  /// Tamaño de la imagen procesada (px), para medir distancias sin deformarlas.
  final double anchoImagen;
  final double altoImagen;

  const ResultadoPose({
    required this.seq,
    this.ts = 0,
    required this.detectado,
    required this.puntos,
    required this.metricas,
    required this.fase,
    this.estadoRepeticion = 'reposo',
    required this.repeticiones,
    required this.conteoActivo,
    required this.retroalimentacion,
    required this.tiempoInferenciaMs,
    this.repeticionCompletada,
    this.anchoImagen = 0,
    this.altoImagen = 0,
  });

  factory ResultadoPose.desdeJson(Map<String, dynamic> j) {
    final puntos = <String, PuntoRemoto>{};
    (j['landmarks'] as Map<String, dynamic>? ?? {}).forEach((nombre, valor) {
      final v = valor as List<dynamic>;
      puntos[nombre] = PuntoRemoto(
        (v[0] as num).toDouble(),
        (v[1] as num).toDouble(),
        (v[2] as num).toDouble(),
        v.length > 3 && v[3] == 1,
      );
    });
    final metricas = <String, double?>{};
    (j['metrics'] as Map<String, dynamic>? ?? {}).forEach((k, v) {
      metricas[k] = v == null ? null : (v as num).toDouble();
    });
    final tiempos = j['timing_ms'] as Map<String, dynamic>? ?? {};
    final imagen = j['image'] as Map<String, dynamic>? ?? {};
    return ResultadoPose(
      seq: j['seq'] as int,
      ts: (j['ts'] as num?)?.toInt() ?? 0,
      detectado: j['detected'] as bool? ?? false,
      puntos: puntos,
      metricas: metricas,
      fase: j['phase'] as String? ?? 'desconocida',
      estadoRepeticion: j['rep_state'] as String? ?? 'reposo',
      repeticiones: j['reps'] as int? ?? 0,
      conteoActivo: j['counter_enabled'] as bool? ?? false,
      retroalimentacion: (j['feedback'] as List<dynamic>? ?? []).cast<String>(),
      tiempoInferenciaMs: (tiempos['inference'] as num?)?.toDouble() ?? 0,
      repeticionCompletada: j['completed_rep'] as Map<String, dynamic>?,
      anchoImagen: (imagen['w'] as num?)?.toDouble() ?? 0,
      altoImagen: (imagen['h'] as num?)?.toDouble() ?? 0,
    );
  }
}
