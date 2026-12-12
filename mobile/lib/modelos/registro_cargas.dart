/// Registro de pesos de entrenamiento (complemento, fuera del alcance de la
/// tesis): lo que anota el deportista y el resumen que calcula el servidor
/// (`/api/v1/loads` y `/api/v1/loads/summary`).
library;

double _num(dynamic v) => (v as num).toDouble();
double? _numN(dynamic v) => v == null ? null : (v as num).toDouble();

/// Una anotación: ejercicio, carga, series, repeticiones y fecha.
class CargaRegistrada {
  final int id;
  final String ejercicio;
  final double kg;
  final int series;
  final int repeticiones;
  final double? rpe;
  final DateTime fecha;
  final String? notas;
  final double? rmEstimado;

  const CargaRegistrada({
    required this.id,
    required this.ejercicio,
    required this.kg,
    required this.series,
    required this.repeticiones,
    required this.fecha,
    this.rpe,
    this.notas,
    this.rmEstimado,
  });

  factory CargaRegistrada.desdeJson(Map<String, dynamic> j) => CargaRegistrada(
        id: j['id'] as int,
        ejercicio: j['exercise'] as String,
        kg: _num(j['weight_kg']),
        series: j['sets'] as int,
        repeticiones: j['reps'] as int,
        rpe: _numN(j['rpe']),
        fecha: DateTime.parse(j['trained_on'] as String),
        notas: j['notes'] as String?,
        rmEstimado: _numN(j['rm_estimado']),
      );
}

/// Datos que se envían para crear una anotación.
Map<String, dynamic> cargaAJson({
  required String ejercicio,
  required double kg,
  required int series,
  required int repeticiones,
  required DateTime fecha,
  double? rpe,
  String? notas,
}) =>
    {
      'exercise': ejercicio,
      'weight_kg': kg,
      'sets': series,
      'reps': repeticiones,
      'trained_on': '${fecha.year.toString().padLeft(4, '0')}-${fecha.month.toString().padLeft(2, '0')}-'
          '${fecha.day.toString().padLeft(2, '0')}',
      if (rpe != null) 'rpe': rpe,
      if (notas != null && notas.trim().isNotEmpty) 'notes': notas.trim(),
    };

class DiaCargas {
  final DateTime fecha;
  final double cargaMax;
  final double volumen;
  final int series;
  final double? rmEstimado;
  const DiaCargas(this.fecha, this.cargaMax, this.volumen, this.series, this.rmEstimado);

  factory DiaCargas.desdeJson(Map<String, dynamic> j) => DiaCargas(
        DateTime.parse(j['fecha'] as String),
        _num(j['carga_max']),
        _num(j['volumen']),
        j['series'] as int,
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
  final int registros;
  final MarcaCarga mejorCarga;
  final MarcaCarga? mejorRm;
  final double? cambioCargaMax;

  const ResumenEjercicioCargas(this.dias, this.registros, this.mejorCarga, this.mejorRm, this.cambioCargaMax);

  factory ResumenEjercicioCargas.desdeJson(Map<String, dynamic> j) => ResumenEjercicioCargas(
        (j['dias'] as List).map((d) => DiaCargas.desdeJson(d as Map<String, dynamic>)).toList(),
        j['registros'] as int,
        MarcaCarga.desdeJson(j['mejor_carga'])!,
        MarcaCarga.desdeJson(j['mejor_rm_estimado']),
        _numN(j['cambio_carga_max']),
      );
}

class ResumenCargas {
  final Map<String, ResumenEjercicioCargas> ejercicios;
  final String formula;
  final int maxReps1rm;
  final String nota;

  const ResumenCargas(this.ejercicios, this.formula, this.maxReps1rm, this.nota);

  factory ResumenCargas.desdeJson(Map<String, dynamic> j) {
    final m = (j['metodo'] as Map<String, dynamic>?) ?? const {};
    return ResumenCargas(
      (j['ejercicios'] as Map<String, dynamic>)
          .map((k, v) => MapEntry(k, ResumenEjercicioCargas.desdeJson(v as Map<String, dynamic>))),
      m['formula_1rm'] as String? ?? '',
      m['max_reps_1rm'] as int? ?? 10,
      m['nota'] as String? ?? '',
    );
  }
}
