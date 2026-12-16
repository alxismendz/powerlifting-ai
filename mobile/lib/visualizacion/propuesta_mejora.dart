/// Propuesta para mejorar la técnica: retroalimentación al deportista al
/// terminar la sesión, construida SOLO con lo que midió el servidor.
///
/// Reglas de honestidad:
/// * Un "corrige esto" solo sale de una regla con umbral configurado que el
///   servidor marcó `no_cumple` (su mensaje `feedback_fail`).
/// * Sin umbrales, la propuesta es comparativa: compara cada repetición con
///   las demás de la misma sesión (consistencia), no con un valor ideal.
/// * La calidad de la toma se informa aparte: si la cámara no ve las
///   articulaciones, las medidas no son fiables.
/// * Nada de diagnóstico médico ni predicción de lesiones.
library;

import 'dart:math' as math;

import '../modelos/sesion_registrada.dart';
import '../red/protocolo.dart';
import 'catalogo_metricas.dart';
import 'registro_sesion.dart';

enum TipoObservacion { corregir, consistencia, mantener, captura, pendiente }

class Observacion {
  final TipoObservacion tipo;
  final String titulo;
  final String detalle;

  /// Característica a dibujar en la comparación entre repeticiones (si aplica).
  final String? caracteristica;

  /// Repeticiones a resaltar en la gráfica.
  final Set<int> resaltar;

  /// Veredicto basado en un umbral borrador (no validado).
  final bool borrador;

  const Observacion(this.tipo, this.titulo, this.detalle,
      {this.caracteristica, this.resaltar = const {}, this.borrador = false});
}

/// Qué conviene que sea consistente en cada ejercicio y cómo se lee "más" o
/// "menos" (solo para redactar; no implica cuál es correcto).
class _Clave {
  final String caracteristica;
  final String que; // "la profundidad"
  final String menor; // texto cuando el valor es el más bajo
  final String mayor; // texto cuando el valor es el más alto
  final String consejo;
  const _Clave(this.caracteristica, this.que, this.menor, this.mayor, this.consejo);
}

const Map<String, List<_Clave>> _claves = {
  'squat': [
    _Clave('max_depth_offset', 'la profundidad', 'bajó menos', 'bajó más',
        'Busca llegar a la misma profundidad en todas las repeticiones.'),
    _Clave('min_knee_angle', 'la flexión de rodilla', 'flexionó más la rodilla', 'flexionó menos la rodilla',
        'Mantén el mismo recorrido de rodilla en cada repetición.'),
    _Clave('max_trunk_inclination', 'la inclinación del tronco', 'mantuvo el tronco más vertical',
        'inclinó más el tronco', 'Intenta conservar la misma postura del tronco en todas las repeticiones.'),
  ],
  'deadlift': [
    _Clave('hip_angle_at_lockout', 'la extensión de cadera al final', 'extendió menos la cadera',
        'extendió más la cadera', 'Termina cada repetición con la misma extensión de cadera.'),
    _Clave('knee_angle_at_lockout', 'la extensión de rodilla al final', 'extendió menos la rodilla',
        'extendió más la rodilla', 'Termina cada repetición con la misma extensión de rodilla.'),
    _Clave('shoulder_ahead_at_lockout', 'la posición del hombro al final', 'terminó con el hombro más atrás',
        'terminó con el hombro más adelante', 'Repite la misma posición final de hombros.'),
  ],
  'bench_press': [
    _Clave('min_elbow_angle', 'el recorrido del codo', 'flexionó más el codo', 'flexionó menos el codo',
        'Baja la barra con el mismo recorrido en cada repetición.'),
    _Clave('elbow_angle_end', 'la extensión del codo al final', 'extendió menos los codos', 'extendió más los codos',
        'Termina cada repetición con la misma extensión de codos.'),
    _Clave('max_symmetry_index', 'la asimetría entre brazos', 'fue más simétrica', 'fue más asimétrica',
        'Procura empujar igual con ambos brazos.'),
  ],
};

String _claveSubida(String ejercicio) =>
    ejercicio == 'deadlift' ? 'time_to_critical_point_s' : 'time_from_critical_point_s';

/// Características que se comparan entre repeticiones para un ejercicio.
List<String> caracteristicasComparables(String ejercicio) => [
      for (final c in _claves[ejercicio] ?? const <_Clave>[]) c.caracteristica,
      'time_to_critical_point_s',
      'time_from_critical_point_s',
    ];

String _lista(Iterable<int> reps) {
  final l = reps.map((r) => 'R$r').toList();
  if (l.length <= 1) return l.join();
  return '${l.sublist(0, l.length - 1).join(', ')} y ${l.last}';
}

/// Dispersión relativa al eje físico de la variable (0-1). Se usa solo para
/// ordenar qué comentar primero, nunca como criterio técnico.
double _dispersion(InfoMetrica info, List<double> v) {
  final ancho = info.maximo - info.minimo;
  if (ancho.isNaN || ancho <= 0) return 0;
  return (v.reduce(math.max) - v.reduce(math.min)) / ancho;
}

List<Observacion> generarPropuesta({
  required String ejercicio,
  String? vista,
  required List<RepeticionRegistrada> repeticiones,
  RegistroSesion? registro,
}) {
  final obs = <Observacion>[];

  // 1. Criterios con umbral que no se cumplieron (decisión del servidor).
  final fallos = <String, (ReglaEvaluada, Set<int>)>{};
  final cumplidas = <String, (ReglaEvaluada, Set<int>)>{};
  final pendientes = <String, String>{};
  for (final r in repeticiones) {
    for (final g in r.reglas) {
      if (g.estado == 'no_cumple') {
        fallos.putIfAbsent(g.id, () => (g, <int>{})).$2.add(r.indice);
      } else if (g.estado == 'cumple') {
        cumplidas.putIfAbsent(g.id, () => (g, <int>{})).$2.add(r.indice);
      } else if (g.estado == 'no_configurado') {
        pendientes[g.id] = g.descripcion;
      }
    }
  }
  for (final (g, reps) in fallos.values) {
    final car = g.caracteristica.isNotEmpty ? g.caracteristica : caracteristicaDeRegla[g.id];
    obs.add(Observacion(
      TipoObservacion.corregir,
      g.mensaje.isNotEmpty ? g.mensaje : g.descripcion,
      '${g.descripcion}: no se cumplió en ${_lista(reps)} de ${repeticiones.length} repeticiones'
      '${g.tipo == 'reglamentario' ? ' (criterio reglamentario).' : ' (criterio biomecánico, no es falta reglamentaria).'}'
      '${g.esBorrador ? ' El umbral aún no está validado: tómalo como orientación.' : ''}',
      caracteristica: car,
      resaltar: reps,
      borrador: g.esBorrador,
    ));
  }

  // 2. Consistencia entre repeticiones (sin umbrales: compara la sesión
  //    consigo misma).
  if (repeticiones.length >= 2) {
    final candidatas = <(double, Observacion)>[];
    for (final c in _claves[ejercicio] ?? const <_Clave>[]) {
      final info = infoCaracteristica(c.caracteristica);
      final valores = <int, double>{
        for (final r in repeticiones)
          if (r.caracteristicas[c.caracteristica] != null) r.indice: r.caracteristicas[c.caracteristica]!,
      };
      if (info == null || valores.length < 2) continue;
      final lista = valores.values.toList();
      final media = lista.reduce((a, b) => a + b) / lista.length;
      final repMin = valores.entries.reduce((a, b) => a.value <= b.value ? a : b);
      final repMax = valores.entries.reduce((a, b) => a.value >= b.value ? a : b);
      // Se señala la repetición más alejada de la media de la sesión.
      final atipica = (repMax.value - media).abs() >= (media - repMin.value).abs() ? repMax : repMin;
      final texto = atipica == repMin ? c.menor : c.mayor;
      candidatas.add((
        _dispersion(info, lista),
        Observacion(
          TipoObservacion.consistencia,
          'Consistencia en ${c.que}',
          'En R${atipica.key} $texto que en el resto (${info.formatear(atipica.value)} frente a una media de '
              '${info.formatear(media)}; rango ${info.formatear(repMin.value)}–${info.formatear(repMax.value)}). '
              '${c.consejo}',
          caracteristica: c.caracteristica,
          resaltar: {atipica.key},
        ),
      ));
    }
    candidatas.sort((a, b) => b.$1.compareTo(a.$1));
    obs.addAll(candidatas.map((e) => e.$2));

    // Tempo de la fase concéntrica (subida): en sentadilla y press va después
    // del punto crítico; en peso muerto el contador empieza abajo, va antes.
    final claveSubida = _claveSubida(ejercicio);
    final subida = <int, double>{
      for (final r in repeticiones)
        if (r.caracteristicas[claveSubida] != null) r.indice: r.caracteristicas[claveSubida]!,
    };
    if (subida.length >= 2) {
      final lenta = subida.entries.reduce((a, b) => a.value >= b.value ? a : b);
      final rapida = subida.entries.reduce((a, b) => a.value <= b.value ? a : b);
      obs.add(Observacion(
        TipoObservacion.consistencia,
        'Ritmo de la subida',
        'La subida duró de ${rapida.value.toStringAsFixed(2)} s (R${rapida.key}) a '
            '${lenta.value.toStringAsFixed(2)} s (R${lenta.key}). Si la subida se alarga en las últimas '
            'repeticiones puede deberse a fatiga; compáralo con la carga y el número de repeticiones. '
            'Es orientativo: con unos 8 fotogramas por segundo cada tiempo tiene un margen de ±0,1 s o más.',
        caracteristica: claveSubida,
        resaltar: {lenta.key},
      ));
    }
  }

  // 3. Lo que ya se cumple (refuerzo positivo), solo con umbral configurado.
  for (final (g, reps) in cumplidas.values) {
    if (fallos.containsKey(g.id)) continue;
    obs.add(Observacion(
        TipoObservacion.mantener,
        'Mantén: ${g.descripcion.toLowerCase()}',
        'Se cumplió en todas las repeticiones evaluadas (${reps.length}).'
            '${g.esBorrador ? ' El umbral aún no está validado.' : ''}',
        borrador: g.esBorrador));
  }

  // 4. Calidad de la toma: si no se ven las articulaciones, no hay medida.
  final reg = registro;
  final senales = metricasDe(ejercicio, vista);
  final senal = senales.isEmpty ? null : senales.first;
  if (reg != null && !reg.vacio && senal != null) {
    final cobertura = reg.cobertura(senal.clave);
    if (cobertura < 0.9) {
      obs.add(Observacion(
        TipoObservacion.captura,
        'Mejora la toma de video',
        '${senal.nombre} solo se pudo medir en el ${(cobertura * 100).toStringAsFixed(0)} % de los '
            'fotogramas. Coloca la cámara ${vistaDe(ejercicio, vista) == 'frontal' ? 'de frente' : 'de lado'}, a la altura de la cadera, con todo el cuerpo en el encuadre '
            'y buena luz, para que el análisis sea fiable.',
      ));
    }
  }

  // 5. Criterios aún sin umbral: se dice explícitamente que no se juzgaron.
  final conReferencia = repeticiones.any((r) => r.reglas.any((g) => g.umbral == null && g.referenciaBorrador != null));
  if (pendientes.isNotEmpty) {
    obs.add(Observacion(
      TipoObservacion.pendiente,
      'Criterios aún no evaluados',
      '${pendientes.values.join('; ')}. Tienen la medida, pero su umbral está pendiente de calibrar y '
          'validar, por eso el sistema no indica si se cumplen.'
          '${conReferencia ? ' Algunos muestran una referencia muestral (línea gris en las gráficas) solo como orientación; '
              'no se usa para evaluar.' : ''}',
    ));
  }
  if (repeticiones.isEmpty) {
    obs.add(const Observacion(
      TipoObservacion.pendiente,
      'Sin repeticiones completas',
      'No se detectó ninguna repetición completa, así que no hay comparación entre repeticiones. '
          'Revisa que el contador esté activo y que la toma muestre el movimiento completo.',
    ));
  }
  return obs;
}
