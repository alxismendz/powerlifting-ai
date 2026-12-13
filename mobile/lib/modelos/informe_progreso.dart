/// Informe de progreso (experimental) que calcula el servidor en
/// `/api/v1/progress` (ver `backend/core/progreso.py`).
library;

import 'registro_cargas.dart';

double? _num(dynamic v) => v is num ? v.toDouble() : null;

const Map<String, String> textoInterpretacion = {
  'mejora': 'Mejora',
  'empeora': 'Empeora',
  'sin_tendencia_clara': 'Sin tendencia clara',
  'sube': 'Sube',
  'baja': 'Baja',
  'datos_insuficientes': 'Datos insuficientes',
};

class ProyeccionProgreso {
  final bool disponible;
  final String motivo;
  final double? dia;
  final double? valor;
  final double? minimo;
  final double? maximo;
  final double? horizonteDias;
  final bool recortada;
  final String? fecha;

  const ProyeccionProgreso({
    required this.disponible,
    this.motivo = '',
    this.dia,
    this.valor,
    this.minimo,
    this.maximo,
    this.horizonteDias,
    this.recortada = false,
    this.fecha,
  });

  factory ProyeccionProgreso.desdeJson(Map<String, dynamic>? j) {
    if (j == null) return const ProyeccionProgreso(disponible: false);
    final ip = (j['ip95'] as List?)?.map(_num).toList();
    return ProyeccionProgreso(
      disponible: j['disponible'] == true,
      motivo: j['motivo'] as String? ?? '',
      dia: _num(j['dia']),
      valor: _num(j['valor']),
      minimo: ip == null ? null : ip[0],
      maximo: ip == null ? null : ip[1],
      horizonteDias: _num(j['horizonte_dias']),
      recortada: j['recortada'] == true,
      fecha: j['fecha'] as String?,
    );
  }
}

class TendenciaProgreso {
  final bool disponible;
  final String motivo;
  final double? pendienteSemana;
  final double? icMin;
  final double? icMax;
  final double? intercepto;
  final String interpretacion;
  final ProyeccionProgreso proyeccion;

  const TendenciaProgreso({
    required this.disponible,
    this.motivo = '',
    this.pendienteSemana,
    this.icMin,
    this.icMax,
    this.intercepto,
    this.interpretacion = 'datos_insuficientes',
    this.proyeccion = const ProyeccionProgreso(disponible: false),
  });

  factory TendenciaProgreso.desdeJson(Map<String, dynamic>? j) {
    if (j == null) return const TendenciaProgreso(disponible: false);
    final ic = (j['ic95_por_semana'] as List?)?.map(_num).toList();
    return TendenciaProgreso(
      disponible: j['disponible'] == true,
      motivo: j['motivo'] as String? ?? '',
      pendienteSemana: _num(j['pendiente_por_semana']),
      icMin: ic == null ? null : ic[0],
      icMax: ic == null ? null : ic[1],
      intercepto: _num(j['intercepto']),
      interpretacion: j['interpretacion'] as String? ?? 'datos_insuficientes',
      proyeccion: ProyeccionProgreso.desdeJson(j['proyeccion'] as Map<String, dynamic>?),
    );
  }
}

class SesionProgreso {
  final DateTime fecha;
  final double? dia;
  final bool valida;
  final int repeticiones;
  final int evaluadas;
  final int sinFallas;
  final double? tasaSinFallas;
  final Map<String, double?> tasaFallaPorRegla;

  const SesionProgreso({
    required this.fecha,
    required this.dia,
    required this.valida,
    required this.repeticiones,
    required this.evaluadas,
    required this.sinFallas,
    required this.tasaSinFallas,
    required this.tasaFallaPorRegla,
  });

  factory SesionProgreso.desdeJson(Map<String, dynamic> j) {
    final reglas = (j['reglas'] as Map<String, dynamic>? ?? {});
    return SesionProgreso(
      fecha: DateTime.parse(j['fecha'] as String).toLocal(),
      dia: _num(j['dia']),
      valida: j['valida'] == true,
      repeticiones: j['repeticiones'] as int? ?? 0,
      evaluadas: j['evaluadas'] as int? ?? 0,
      sinFallas: j['sin_fallas'] as int? ?? 0,
      tasaSinFallas: _num(j['tasa_sin_fallas']),
      tasaFallaPorRegla: {
        for (final e in reglas.entries) e.key: _num((e.value as Map<String, dynamic>)['tasa_falla']),
      },
    );
  }
}

class ReglaProgreso {
  final String id;
  final String descripcion;
  final bool soloReferencia;
  final TendenciaProgreso tasaFalla;
  final TendenciaProgreso valorMedio;
  final double? fallaPrimera;
  final double? fallaSegunda;

  const ReglaProgreso({
    required this.id,
    required this.descripcion,
    required this.soloReferencia,
    required this.tasaFalla,
    required this.valorMedio,
    this.fallaPrimera,
    this.fallaSegunda,
  });
}

class EjercicioProgreso {
  final String id;
  final List<SesionProgreso> sesiones;
  final List<ReglaProgreso> reglas;
  final int totalSesiones;
  final int sesionesValidas;
  final int repeticiones;
  final int evaluadas;
  final int veredictosReevaluados;
  final TendenciaProgreso sinFallas;
  final bool mitadesDisponibles;
  final int sesionesPorMitad;
  final double? sinFallasPrimera;
  final double? sinFallasSegunda;

  const EjercicioProgreso({
    required this.id,
    required this.sesiones,
    required this.reglas,
    required this.totalSesiones,
    required this.sesionesValidas,
    required this.repeticiones,
    required this.evaluadas,
    required this.veredictosReevaluados,
    required this.sinFallas,
    required this.mitadesDisponibles,
    required this.sesionesPorMitad,
    this.sinFallasPrimera,
    this.sinFallasSegunda,
  });

  List<SesionProgreso> get validas => sesiones.where((s) => s.valida).toList();

  factory EjercicioProgreso.desdeJson(String id, Map<String, dynamic> j) {
    final tot = j['totales'] as Map<String, dynamic>? ?? {};
    final mit = j['mitades'] as Map<String, dynamic>? ?? {};
    final primera = mit['primera'] as Map<String, dynamic>?;
    final segunda = mit['segunda'] as Map<String, dynamic>?;
    final tend = j['tendencia'] as Map<String, dynamic>? ?? {};
    final tendReglas = tend['reglas'] as Map<String, dynamic>? ?? {};
    final reglas = <ReglaProgreso>[];
    for (final e in (j['reglas'] as Map<String, dynamic>? ?? {}).entries) {
      final info = e.value as Map<String, dynamic>;
      final t = tendReglas[e.key] as Map<String, dynamic>? ?? {};
      double? falla(Map<String, dynamic>? m) =>
          _num(((m?['reglas'] as Map<String, dynamic>?)?[e.key] as Map<String, dynamic>?)?['tasa_falla']);
      reglas.add(ReglaProgreso(
        id: e.key,
        descripcion: info['descripcion'] as String? ?? e.key,
        soloReferencia: info['solo_referencia'] == true,
        tasaFalla: TendenciaProgreso.desdeJson(t['tasa_falla'] as Map<String, dynamic>?),
        valorMedio: TendenciaProgreso.desdeJson(t['valor_medio'] as Map<String, dynamic>?),
        fallaPrimera: falla(primera),
        fallaSegunda: falla(segunda),
      ));
    }
    return EjercicioProgreso(
      id: id,
      sesiones: (j['sesiones'] as List? ?? []).map((s) => SesionProgreso.desdeJson(s as Map<String, dynamic>)).toList(),
      reglas: reglas,
      totalSesiones: tot['sesiones'] as int? ?? 0,
      sesionesValidas: tot['sesiones_validas'] as int? ?? 0,
      repeticiones: tot['repeticiones'] as int? ?? 0,
      evaluadas: tot['evaluadas'] as int? ?? 0,
      veredictosReevaluados: tot['veredictos_reevaluados'] as int? ?? 0,
      sinFallas: TendenciaProgreso.desdeJson(tend['tasa_sin_fallas'] as Map<String, dynamic>?),
      mitadesDisponibles: mit['disponible'] == true,
      sesionesPorMitad: primera?['sesiones'] as int? ?? 0,
      sinFallasPrimera: _num(primera?['tasa_sin_fallas']),
      sinFallasSegunda: _num(segunda?['tasa_sin_fallas']),
    );
  }
}

class InformeProgreso {
  final Map<String, EjercicioProgreso> ejercicios;
  final int minRepeticionesSesion;
  final int minSesionesTendencia;
  final double minDiasProyeccion;
  final String nota;

  /// Complemento: peso anotado en las sesiones (gráfica aparte).
  final ResumenCargas cargas;

  const InformeProgreso({
    required this.ejercicios,
    required this.minRepeticionesSesion,
    required this.minSesionesTendencia,
    required this.minDiasProyeccion,
    required this.nota,
    this.cargas = ResumenCargas.vacio,
  });

  factory InformeProgreso.desdeJson(Map<String, dynamic> j) {
    final m = j['metodo'] as Map<String, dynamic>? ?? {};
    return InformeProgreso(
      ejercicios: {
        for (final e in (j['ejercicios'] as Map<String, dynamic>? ?? {}).entries)
          e.key: EjercicioProgreso.desdeJson(e.key, e.value as Map<String, dynamic>),
      },
      minRepeticionesSesion: m['min_repeticiones_por_sesion'] as int? ?? 3,
      minSesionesTendencia: m['min_sesiones_tendencia'] as int? ?? 5,
      minDiasProyeccion: _num(m['min_dias_proyeccion']) ?? 7,
      nota: m['nota'] as String? ?? '',
      cargas: ResumenCargas.desdeJson(j['cargas'] as Map<String, dynamic>?),
    );
  }
}
