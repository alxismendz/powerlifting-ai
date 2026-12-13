/// Contenido de la historia para redes sociales (complemento, fuera del
/// alcance de la tesis): se arma solo con lo que ya calcula el informe de
/// progreso (`/api/v1/progress`). No inventa cifras: si falta un dato, esa
/// parte no aparece.
library;

import '../modelos/informe_progreso.dart';
import '../red/protocolo.dart';

/// Técnica: repeticiones sin fallas.
class TecnicaHistoria {
  /// % sin fallas de las primeras y de las últimas sesiones (null si el
  /// informe no tiene suficientes sesiones para compararlas).
  final double? antes;
  final double? despues;
  final int sesionesPorMitad;

  /// % sin fallas de la última sesión válida.
  final double ultima;

  /// % sin fallas de cada sesión válida, en orden (para la mini gráfica).
  final List<double> serie;

  /// Lectura de la tendencia ("Mejora", "Sin tendencia clara"…), o null si
  /// no hay datos suficientes.
  final String? tendencia;
  final bool mejora;

  const TecnicaHistoria({
    this.antes,
    this.despues,
    this.sesionesPorMitad = 0,
    required this.ultima,
    required this.serie,
    this.tendencia,
    this.mejora = false,
  });

  bool get comparaMitades => antes != null && despues != null;
}

/// Peso de la barra anotado en las sesiones.
class PesoHistoria {
  final double mejorCarga;
  final double? mejorRm;

  /// Carga máxima del último día menos la del primero (null con un solo día).
  final double? cambio;
  final DateTime primerDia;
  final List<double> serie;

  const PesoHistoria({
    required this.mejorCarga,
    this.mejorRm,
    this.cambio,
    required this.primerDia,
    required this.serie,
  });
}

class DatosHistoria {
  final String ejercicio;
  final int sesiones;
  final DateTime? desde;
  final DateTime? hasta;
  final TecnicaHistoria? tecnica;
  final PesoHistoria? peso;

  const DatosHistoria({
    required this.ejercicio,
    required this.sesiones,
    this.desde,
    this.hasta,
    this.tecnica,
    this.peso,
  });

  bool get vacia => tecnica == null && peso == null;
}

/// ¿Qué partes puede mostrar la historia de [ejercicio]?
({bool tecnica, bool pesos}) partesDisponibles(InformeProgreso informe, String ejercicio) {
  final ej = informe.ejercicios[ejercicio];
  final validas = ej?.validas.where((s) => s.tasaSinFallas != null) ?? const [];
  return (tecnica: validas.isNotEmpty, pesos: informe.cargas.ejercicios.containsKey(ejercicio));
}

DatosHistoria construirDatosHistoria(
  InformeProgreso informe,
  String ejercicio, {
  bool tecnica = true,
  bool pesos = true,
}) {
  final ej = informe.ejercicios[ejercicio];
  final c = informe.cargas.ejercicios[ejercicio];

  TecnicaHistoria? t;
  final validas = ej?.validas.where((s) => s.tasaSinFallas != null).toList() ?? const [];
  if (tecnica && ej != null && validas.isNotEmpty) {
    final tend = ej.sinFallas;
    t = TecnicaHistoria(
      antes: ej.mitadesDisponibles ? ej.sinFallasPrimera : null,
      despues: ej.mitadesDisponibles ? ej.sinFallasSegunda : null,
      sesionesPorMitad: ej.sesionesPorMitad,
      ultima: validas.last.tasaSinFallas!,
      serie: [for (final s in validas) s.tasaSinFallas!],
      tendencia: tend.disponible ? textoInterpretacion[tend.interpretacion] : null,
      mejora: tend.disponible && tend.interpretacion == 'mejora',
    );
  }

  PesoHistoria? p;
  if (pesos && c != null && c.dias.isNotEmpty) {
    p = PesoHistoria(
      mejorCarga: c.mejorCarga.kg,
      mejorRm: c.mejorRm?.kg,
      cambio: c.dias.length > 1 ? c.cambioCargaMax : null,
      primerDia: c.dias.first.fecha,
      serie: [for (final d in c.dias) d.cargaMax],
    );
  }

  final fechas = <DateTime>[
    for (final s in ej?.sesiones ?? const <SesionProgreso>[]) s.fecha,
    if (c != null)
      for (final d in c.dias) d.fecha,
  ]..sort();

  return DatosHistoria(
    ejercicio: ejerciciosDisponibles[ejercicio] ?? ejercicio,
    sesiones: ej?.totalSesiones ?? c?.sesionesConPeso ?? 0,
    desde: fechas.isEmpty ? null : fechas.first,
    hasta: fechas.isEmpty ? null : fechas.last,
    tecnica: t,
    peso: p,
  );
}
