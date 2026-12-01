/// Sesiones guardadas en el servidor (GET /api/v1/sessions y
/// GET /api/v1/sessions/{id}). Solo interpreta JSON: no hace peticiones.
library;

class SesionResumida {
  final String id;
  final String ejercicio;
  final DateTime? inicio;
  final int fotogramas;
  final int? repeticiones;
  final String motorPose;

  const SesionResumida({
    required this.id,
    required this.ejercicio,
    required this.inicio,
    required this.fotogramas,
    required this.repeticiones,
    required this.motorPose,
  });

  factory SesionResumida.desdeJson(Map<String, dynamic> j) => SesionResumida(
        id: j['id'] as String,
        ejercicio: j['exercise'] as String? ?? '',
        inicio: _fecha(j['started_at']),
        fotogramas: (j['frames'] as num?)?.toInt() ?? 0,
        repeticiones: (j['repetitions'] as num?)?.toInt(),
        motorPose: j['pose_backend'] as String? ?? '',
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

  const ReglaEvaluada(this.id, this.descripcion, this.tipo, this.estado, this.valor, this.umbral, this.mensaje);

  factory ReglaEvaluada.desdeJson(Map<String, dynamic> j) => ReglaEvaluada(
        j['rule_id'] as String? ?? '',
        j['description'] as String? ?? '',
        j['kind'] as String? ?? '',
        j['status'] as String? ?? '',
        (j['value'] as num?)?.toDouble(),
        (j['threshold'] as num?)?.toDouble(),
        j['message'] as String? ?? '',
      );
}

class RepeticionRegistrada {
  final int indice;
  final Map<String, double?> caracteristicas;
  final List<ReglaEvaluada> reglas;

  const RepeticionRegistrada(this.indice, this.caracteristicas, this.reglas);

  factory RepeticionRegistrada.desdeJson(Map<String, dynamic> j) => RepeticionRegistrada(
        (j['index'] as num?)?.toInt() ?? 0,
        (j['features'] as Map<String, dynamic>? ?? {})
            .map((k, v) => MapEntry(k, v == null ? null : (v as num).toDouble())),
        (j['rules'] as List<dynamic>? ?? [])
            .map((r) => ReglaEvaluada.desdeJson(r as Map<String, dynamic>))
            .toList(),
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
  final Map<String, dynamic> diagnostico;
  final List<RepeticionRegistrada> repeticiones;

  const SesionDetallada({
    required this.id,
    required this.ejercicio,
    required this.inicio,
    required this.fotogramas,
    required this.inferenciaMediaMs,
    required this.tasaDeteccion,
    required this.conteoActivo,
    required this.diagnostico,
    required this.repeticiones,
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
      diagnostico: resumen['diagnostics'] as Map<String, dynamic>? ?? {},
      repeticiones: (j['repetitions'] as List<dynamic>? ?? [])
          .map((r) => RepeticionRegistrada.desdeJson(r as Map<String, dynamic>))
          .toList(),
    );
  }
}

/// El servidor guarda la hora en UTC; se muestra en la hora local del teléfono.
DateTime? _fecha(dynamic v) {
  if (v is! String) return null;
  final texto = v.endsWith('Z') || v.contains('+') ? v : '${v}Z';
  return DateTime.tryParse(texto)?.toLocal();
}
