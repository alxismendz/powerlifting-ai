/// Peso de la barra anotado en cada sesión (complemento, fuera del alcance de
/// la tesis) y su resumen para el informe de progreso.
library;

double _num(dynamic v) => (v as num).toDouble();
double? _numN(dynamic v) => v == null ? null : (v as num).toDouble();

/// Peso anotado en una sesión. Las repeticiones son las contadas por la sesión
/// salvo que el deportista las haya corregido.
class CargaSesion {
  final double kg;
  final int? repeticiones;
  final bool repeticionesCorregidas;
  final double? rpe;
  final String? notas;
  final double? rmEstimado;

  const CargaSesion({
    required this.kg,
    this.repeticiones,
    this.repeticionesCorregidas = false,
    this.rpe,
    this.notas,
    this.rmEstimado,
  });

  static CargaSesion? desdeJson(dynamic j) {
    if (j is! Map<String, dynamic>) return null;
    return CargaSesion(
      kg: _num(j['weight_kg']),
      repeticiones: (j['reps'] as num?)?.toInt(),
      repeticionesCorregidas: j['reps_corregidas'] as bool? ?? false,
      rpe: _numN(j['rpe']),
      notas: j['notes'] as String?,
      rmEstimado: _numN(j['rm_estimado']),
    );
  }
}

/// Cuerpo de PUT /api/v1/sessions/{id}/load. [repeticiones] null = las contadas.
Map<String, dynamic> pesoSesionAJson({required double kg, int? repeticiones, double? rpe, String? notas}) => {
      'weight_kg': kg,
      if (repeticiones != null) 'reps': repeticiones,
      if (rpe != null) 'rpe': rpe,
      if (notas != null && notas.trim().isNotEmpty) 'notes': notas.trim(),
    };

class DiaCargas {
  final DateTime fecha;
  final double cargaMax;
  final double volumen;
  final int sesiones;
  final double? rmEstimado;
  const DiaCargas(this.fecha, this.cargaMax, this.volumen, this.sesiones, this.rmEstimado);

  factory DiaCargas.desdeJson(Map<String, dynamic> j) => DiaCargas(
        DateTime.parse(j['fecha'] as String),
        _num(j['carga_max']),
        _num(j['volumen']),
        j['sesiones'] as int,
        _numN(j['rm_estimado']),
      );
}

class MarcaCarga {
  final double kg;
  final DateTime fecha;
  const MarcaCarga(this.kg, this.fecha);
  static MarcaCarga? desdeJson(dynamic j) =>
      j == null ? null : MarcaCarga(_num(j['kg']), DateTime.parse(j['fecha'] as String));
}

class ResumenEjercicioCargas {
  final List<DiaCargas> dias;
  final int sesionesConPeso;
  final MarcaCarga mejorCarga;
  final MarcaCarga? mejorRm;
  final double? cambioCargaMax;

  const ResumenEjercicioCargas(this.dias, this.sesionesConPeso, this.mejorCarga, this.mejorRm, this.cambioCargaMax);

  factory ResumenEjercicioCargas.desdeJson(Map<String, dynamic> j) => ResumenEjercicioCargas(
        (j['dias'] as List).map((d) => DiaCargas.desdeJson(d as Map<String, dynamic>)).toList(),
        j['sesiones_con_peso'] as int,
        MarcaCarga.desdeJson(j['mejor_carga'])!,
        MarcaCarga.desdeJson(j['mejor_rm_estimado']),
        _numN(j['cambio_carga_max']),
      );
}

/// Bloque `cargas` de GET /api/v1/progress.
class ResumenCargas {
  final Map<String, ResumenEjercicioCargas> ejercicios;
  final String formula;
  final int maxReps1rm;
  final String nota;

  const ResumenCargas(this.ejercicios, this.formula, this.maxReps1rm, this.nota);

  static const vacio = ResumenCargas({}, '', 10, '');

  factory ResumenCargas.desdeJson(Map<String, dynamic>? j) {
    if (j == null) return vacio;
    final m = (j['metodo'] as Map<String, dynamic>?) ?? const {};
    return ResumenCargas(
      (j['ejercicios'] as Map<String, dynamic>? ?? const {})
          .map((k, v) => MapEntry(k, ResumenEjercicioCargas.desdeJson(v as Map<String, dynamic>))),
      m['formula_1rm'] as String? ?? '',
      m['max_reps_1rm'] as int? ?? 10,
      m['nota'] as String? ?? '',
    );
  }
}
