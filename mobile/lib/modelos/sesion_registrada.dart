/// Sesiones guardadas en el servidor (GET /api/v1/sessions y
/// GET /api/v1/sessions/{id}). Solo interpreta JSON: no hace peticiones.
library;

import 'registro_cargas.dart';

class SesionResumida {
  final String id;
  final String ejercicio;
  final DateTime? inicio;
  final int fotogramas;
  final int? repeticiones;
  final String motorPose;

  /// Peso anotado por el deportista (complemento); null si no tiene.
  final CargaSesion? carga;

  const SesionResumida({
    required this.id,
    required this.ejercicio,
    required this.inicio,
    required this.fotogramas,
    required this.repeticiones,
    required this.motorPose,
    this.carga,
  });

  factory SesionResumida.desdeJson(Map<String, dynamic> j) => SesionResumida(
        id: j['id'] as String,
        ejercicio: j['exercise'] as String? ?? '',
        inicio: _fecha(j['started_at']),
        fotogramas: (j['frames'] as num?)?.toInt() ?? 0,
        repeticiones: (j['repetitions'] as num?)?.toInt(),
        motorPose: j['pose_backend'] as String? ?? '',
        carga: CargaSesion.desdeJson(j['load']),
      );
}

class ReglaEvaluada {
  final String id;
  final String descripcion;
  final String tipo; // reglamentario | biomecanico
  final String estado; // cumple | no_cumple | no_evaluable | no_configurado
  final double? valor;
  final double? umbral;
  final String mensaje;

  /// Característica evaluada y comparador (">=", "<=", ">", "<"). Vacíos en
  /// sesiones guardadas antes de que el servidor los enviara.
  final String caracteristica;
  final String comparador;
  final String fuente;

  /// Madurez del umbral: pendiente | borrador | validado (vacío en sesiones antiguas).
  final String estadoUmbral;

  bool get esBorrador => estadoUmbral == 'borrador';

  /// Valor de referencia borrador (no decide el estado) y su limitación.
  final double? referenciaBorrador;
  final String notaBorrador;

  const ReglaEvaluada(this.id, this.descripcion, this.tipo, this.estado, this.valor, this.umbral, this.mensaje,
      {this.caracteristica = '',
      this.comparador = '',
      this.fuente = '',
      this.estadoUmbral = '',
      this.referenciaBorrador,
      this.notaBorrador = ''});

  factory ReglaEvaluada.desdeJson(Map<String, dynamic> j) => ReglaEvaluada(
        j['rule_id'] as String? ?? '',
        j['description'] as String? ?? '',
        j['kind'] as String? ?? '',
        j['status'] as String? ?? '',
        (j['value'] as num?)?.toDouble(),
        (j['threshold'] as num?)?.toDouble(),
        j['message'] as String? ?? '',
        caracteristica: j['feature'] as String? ?? '',
        comparador: j['comparator'] as String? ?? '',
        fuente: j['source'] as String? ?? '',
        estadoUmbral: j['threshold_status'] as String? ?? '',
        referenciaBorrador: (j['draft_reference'] as num?)?.toDouble(),
        notaBorrador: j['draft_reference_note'] as String? ?? '',
      );
}

class RepeticionRegistrada {
  final int indice;
  final Map<String, double?> caracteristicas;
  final List<ReglaEvaluada> reglas;

  /// Instantes (s, reloj del teléfono) de inicio, punto crítico y fin. Solo
  /// llegan en el resumen en vivo; el historial no los guarda.
  final double? inicioT;
  final double? criticoT;
  final double? finT;

  const RepeticionRegistrada(this.indice, this.caracteristicas, this.reglas, {this.inicioT, this.criticoT, this.finT});

  factory RepeticionRegistrada.desdeJson(Map<String, dynamic> j) => RepeticionRegistrada(
        (j['index'] as num?)?.toInt() ?? 0,
        (j['features'] as Map<String, dynamic>? ?? {}).map((k, v) => MapEntry(k, v is num ? v.toDouble() : null)),
        (j['rules'] as List<dynamic>? ?? []).map((r) => ReglaEvaluada.desdeJson(r as Map<String, dynamic>)).toList(),
        inicioT: (j['start_t'] as num?)?.toDouble(),
        criticoT: (j['turn_t'] as num?)?.toDouble(),
        finT: (j['end_t'] as num?)?.toDouble(),
      );
}

class SesionDetallada {
  final String id;
  final String ejercicio;
  final DateTime? inicio;
  final int fotogramas;
  final double? inferenciaMediaMs;
  final double? tasaDeteccion;
  final bool conteoActivo;

  /// desactivado | experimental | validado (vacío en sesiones antiguas).
  final String estadoConteo;
  final Map<String, dynamic> diagnostico;
  final List<RepeticionRegistrada> repeticiones;

  /// Repeticiones que contó la sesión (resumen) y peso anotado (complemento).
  final int? repeticionesContadas;
  final CargaSesion? carga;

  const SesionDetallada({
    required this.id,
    required this.ejercicio,
    required this.inicio,
    required this.fotogramas,
    required this.inferenciaMediaMs,
    required this.tasaDeteccion,
    required this.conteoActivo,
    this.estadoConteo = '',
    required this.diagnostico,
    required this.repeticiones,
    this.repeticionesContadas,
    this.carga,
  });

  factory SesionDetallada.desdeJson(Map<String, dynamic> j) {
    final resumen = j['summary'] as Map<String, dynamic>? ?? {};
    return SesionDetallada(
      id: j['id'] as String,
      ejercicio: j['exercise'] as String? ?? '',
      inicio: _fecha(j['started_at']),
      fotogramas: (j['frames'] as num?)?.toInt() ?? 0,
      inferenciaMediaMs: (j['mean_inference_ms'] as num?)?.toDouble(),
      tasaDeteccion: (resumen['detection_rate'] as num?)?.toDouble(),
      conteoActivo: resumen['counter_enabled'] as bool? ?? false,
      estadoConteo: resumen['counter_status'] as String? ?? '',
      diagnostico: resumen['diagnostics'] as Map<String, dynamic>? ?? {},
      repeticiones: (j['repetitions'] as List<dynamic>? ?? [])
          .map((r) => RepeticionRegistrada.desdeJson(r as Map<String, dynamic>))
          .toList(),
      repeticionesContadas: (resumen['repetitions'] as num?)?.toInt(),
      carga: CargaSesion.desdeJson(j['load']),
    );
  }
}

/// El servidor guarda la hora en UTC; se muestra en la hora local del teléfono.
DateTime? _fecha(dynamic v) {
  if (v is! String) return null;
  final texto = v.endsWith('Z') || v.contains('+') ? v : '${v}Z';
  return DateTime.tryParse(texto)?.toLocal();
}
