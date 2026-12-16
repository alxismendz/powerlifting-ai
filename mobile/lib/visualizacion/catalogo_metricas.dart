/// Catálogo de las variables que calcula el servidor, con su nombre visible,
/// unidad y rango de dibujo.
///
/// IMPORTANTE: los rangos de este archivo son solo el dominio físico o el eje
/// de la gráfica (p. ej. un ángulo articular va de 0° a 180°). NO son criterios
/// técnicos ni umbrales: los umbrales viven únicamente en
/// `backend/core/exercises/<id>/config.yaml` y llegan con cada regla evaluada.
/// Mantener sincronizado con `backend/core/exercises/<id>/metrics.py` y
/// `features.py`.
library;

import '../red/protocolo.dart';

enum TipoMetrica {
  /// Ángulo articular en el vértice de tres puntos (0-180°).
  angulo,

  /// Inclinación de un segmento respecto a la vertical (0-90°).
  inclinacion,

  /// Valor con signo respecto a una referencia geométrica (0 = referencia).
  bipolar,

  /// Porcentaje no negativo.
  porcentaje,

  /// Duración en segundos.
  tiempo,
}

class InfoMetrica {
  final String clave;
  final String nombre;
  final String nombreCorto;
  final String unidad;
  final TipoMetrica tipo;
  final double minimo;
  final double maximo;
  final String descripcion;

  /// Para ángulos: [extremo, vértice, extremo] sin prefijo de lado
  /// (p. ej. ['hip', 'knee', 'ankle']). Para inclinaciones: [inferior, superior].
  final List<String> articulaciones;

  /// Para variables bipolares: qué significa el lado positivo y el negativo.
  final String? positivo;
  final String? negativo;
  final int decimales;

  const InfoMetrica({
    required this.clave,
    required this.nombre,
    required this.nombreCorto,
    required this.unidad,
    required this.tipo,
    required this.minimo,
    required this.maximo,
    required this.descripcion,
    this.articulaciones = const [],
    this.positivo,
    this.negativo,
    this.decimales = 0,
  });

  String formatear(double? v) {
    if (v == null) return '—';
    final u = unidad.isEmpty ? '' : (unidad == '°' ? '°' : ' $unidad');
    return '${v.toStringAsFixed(decimales)}$u';
  }

  /// Posición 0-1 del valor dentro del eje (recortada a los bordes).
  double fraccion(double v) => ((v - minimo) / (maximo - minimo)).clamp(0.0, 1.0);
}

// --- Variables por fotograma (metrics.py) ---------------------------------

const _anguloRodilla = InfoMetrica(
  clave: 'knee_angle',
  nombre: 'Ángulo de rodilla',
  nombreCorto: 'Rodilla',
  unidad: '°',
  tipo: TipoMetrica.angulo,
  minimo: 0,
  maximo: 180,
  articulaciones: ['hip', 'knee', 'ankle'],
  descripcion: 'Ángulo entre el muslo y la pierna (cadera–rodilla–tobillo) en la '
      'imagen. 180° corresponde a la pierna extendida.',
);

const _anguloCadera = InfoMetrica(
  clave: 'hip_angle',
  nombre: 'Ángulo de cadera',
  nombreCorto: 'Cadera',
  unidad: '°',
  tipo: TipoMetrica.angulo,
  minimo: 0,
  maximo: 180,
  articulaciones: ['shoulder', 'hip', 'knee'],
  descripcion: 'Ángulo entre el tronco y el muslo (hombro–cadera–rodilla). '
      '180° corresponde a la cadera extendida.',
);

const _inclinacionTronco = InfoMetrica(
  clave: 'trunk_inclination',
  nombre: 'Inclinación del tronco',
  nombreCorto: 'Tronco',
  unidad: '°',
  tipo: TipoMetrica.inclinacion,
  minimo: 0,
  maximo: 90,
  articulaciones: ['hip', 'shoulder'],
  descripcion: 'Inclinación del segmento cadera–hombro respecto a la vertical '
      '(0° = tronco vertical). Solo es válida con la cámara nivelada.',
);

const _profundidad = InfoMetrica(
  clave: 'depth_offset',
  nombre: 'Cadera respecto a la rodilla',
  nombreCorto: 'Profundidad',
  unidad: '',
  tipo: TipoMetrica.bipolar,
  minimo: -1,
  maximo: 1,
  decimales: 2,
  positivo: 'cadera por debajo',
  negativo: 'cadera por encima',
  descripcion: 'Diferencia de altura entre el centro de la cadera y el de la '
      'rodilla dividida por la longitud del muslo (seno de su inclinación). 0 = '
      'misma altura. Usa centros articulares estimados, no el pliegue de la '
      'cadera ni el borde de la rodilla que menciona el reglamento.',
);

const _hombroBarra = InfoMetrica(
  clave: 'shoulder_ahead_of_bar',
  nombre: 'Hombro respecto a la muñeca',
  nombreCorto: 'Hombro',
  unidad: '',
  tipo: TipoMetrica.bipolar,
  minimo: -1,
  maximo: 1,
  decimales: 2,
  positivo: 'hombro por delante',
  negativo: 'hombro por detrás',
  descripcion: 'Distancia horizontal entre hombro y muñeca (aproximación de la '
      'barra) en longitudes de tronco. Positivo = hombro por delante de la muñeca.',
);

const _anguloEspalda = InfoMetrica(
  clave: 'back_angle',
  nombre: 'Alineación de la espalda',
  nombreCorto: 'Espalda',
  unidad: '°',
  tipo: TipoMetrica.angulo,
  minimo: 90,
  maximo: 180,
  articulaciones: ['hip', 'shoulder', 'ear'],
  descripcion: 'Ángulo cadera–hombro–oreja. 180° = alineados; un valor menor '
      'indica la espalda o la cabeza curvadas hacia delante. Aproximación 2D: '
      'la cámara no ve la columna.',
);

const _rodillaPunta = InfoMetrica(
  clave: 'knee_forward',
  nombre: 'Rodilla respecto a la punta del pie',
  nombreCorto: 'Rodilla',
  unidad: '',
  tipo: TipoMetrica.bipolar,
  minimo: -1,
  maximo: 1,
  decimales: 2,
  positivo: 'rodilla por delante',
  negativo: 'rodilla por detrás',
  descripcion: 'Distancia horizontal entre la rodilla y la punta del pie, en '
      'longitudes de pierna. Positivo = rodilla por delante de la punta.',
);

const _anguloCodo = InfoMetrica(
  clave: 'elbow_angle',
  nombre: 'Ángulo de codo (media)',
  nombreCorto: 'Codo',
  unidad: '°',
  tipo: TipoMetrica.angulo,
  minimo: 0,
  maximo: 180,
  articulaciones: ['shoulder', 'elbow', 'wrist'],
  descripcion: 'Media de los ángulos hombro–codo–muñeca de ambos brazos. 180° '
      'corresponde al brazo extendido.',
);

const _anguloCodoIzq = InfoMetrica(
  clave: 'elbow_angle_left',
  nombre: 'Ángulo de codo izquierdo',
  nombreCorto: 'Codo izq.',
  unidad: '°',
  tipo: TipoMetrica.angulo,
  minimo: 0,
  maximo: 180,
  articulaciones: ['shoulder', 'elbow', 'wrist'],
  descripcion: 'Ángulo hombro–codo–muñeca del brazo izquierdo.',
);

const _anguloCodoDer = InfoMetrica(
  clave: 'elbow_angle_right',
  nombre: 'Ángulo de codo derecho',
  nombreCorto: 'Codo der.',
  unidad: '°',
  tipo: TipoMetrica.angulo,
  minimo: 0,
  maximo: 180,
  articulaciones: ['shoulder', 'elbow', 'wrist'],
  descripcion: 'Ángulo hombro–codo–muñeca del brazo derecho.',
);

const _simetria = InfoMetrica(
  clave: 'elbow_symmetry_index',
  nombre: 'Asimetría entre brazos',
  nombreCorto: 'Asimetría',
  unidad: '%',
  tipo: TipoMetrica.porcentaje,
  minimo: 0,
  maximo: 30,
  decimales: 1,
  descripcion: 'Diferencia entre los ángulos de ambos codos respecto a su media '
      '(0 % = simétrico). El eje se dibuja hasta 30 %; valores mayores se '
      'muestran en el borde.',
);

const _codoHombro = InfoMetrica(
  clave: 'elbow_below_shoulder',
  nombre: 'Codo respecto al hombro',
  nombreCorto: 'Codo/hombro',
  unidad: '',
  tipo: TipoMetrica.bipolar,
  minimo: -1.5,
  maximo: 1.5,
  decimales: 2,
  positivo: 'codo por debajo',
  negativo: 'codo por encima',
  descripcion: 'Altura del codo respecto al hombro en longitudes de antebrazo. '
      'Positivo = codo por debajo del hombro en la imagen. Es un sustituto 2D: '
      'no detecta el contacto real de la barra con el pecho.',
);

// --- Vista frontal (sentadilla y peso muerto, 2026-12-16) -------------------

const _alturaCadera = InfoMetrica(
  clave: 'hip_height',
  nombre: 'Altura de la cadera',
  nombreCorto: 'Cadera',
  unidad: '',
  tipo: TipoMetrica.porcentaje,
  minimo: 0,
  maximo: 2.5,
  decimales: 2,
  descripcion: 'Altura del centro de la cadera sobre los tobillos, en longitudes de '
      'pierna (rodilla–tobillo). De pie vale cerca de 2 y baja al flexionar. Es la '
      'señal del contador en la vista de frente, donde no se ve la flexión de rodilla.',
);

const _rodillaFrontalIzq = InfoMetrica(
  clave: 'knee_frontal_angle_left',
  nombre: 'Rodilla izquierda vista de frente',
  nombreCorto: 'Rodilla izq.',
  unidad: '°',
  tipo: TipoMetrica.angulo,
  minimo: 90,
  maximo: 180,
  articulaciones: ['hip', 'knee', 'ankle'],
  descripcion: 'Ángulo cadera–rodilla–tobillo de la pierna izquierda visto de frente. '
      '180° = cadera, rodilla y tobillo alineados; menos indica que la rodilla se '
      'sale de esa línea (hacia dentro o hacia fuera). No es la flexión de la rodilla.',
);

const _rodillaFrontalDer = InfoMetrica(
  clave: 'knee_frontal_angle_right',
  nombre: 'Rodilla derecha vista de frente',
  nombreCorto: 'Rodilla der.',
  unidad: '°',
  tipo: TipoMetrica.angulo,
  minimo: 90,
  maximo: 180,
  articulaciones: ['hip', 'knee', 'ankle'],
  descripcion: 'Ángulo cadera–rodilla–tobillo de la pierna derecha visto de frente. '
      '180° = alineados. No es la flexión de la rodilla.',
);

const _rodillaAdentro = InfoMetrica(
  clave: 'knee_valgus',
  nombre: 'Rodilla hacia dentro (la peor)',
  nombreCorto: 'Rodillas',
  unidad: '°',
  tipo: TipoMetrica.bipolar,
  minimo: -30,
  maximo: 30,
  decimales: 0,
  positivo: 'hacia dentro',
  negativo: 'hacia fuera',
  descripcion: 'Ángulo de proyección en el plano frontal: cuánto se sale la rodilla de '
      'la recta cadera–tobillo. Positivo = hacia dentro (hacia la otra pierna). Se '
      'muestra la rodilla que más se desvía. Aproximación 2D.',
);

InfoMetrica _inclinacionLateral(String clave, String nombre, String corto, String que) => InfoMetrica(
      clave: clave,
      nombre: nombre,
      nombreCorto: corto,
      unidad: '°',
      tipo: TipoMetrica.inclinacion,
      minimo: 0,
      maximo: 30,
      decimales: 1,
      descripcion: 'Inclinación de la línea entre $que respecto a la horizontal (0° = '
          'nivelada). Solo es válida con la cámara nivelada. El eje llega a 30°.',
    );

final InfoMetrica _inclinacionHombros =
    _inclinacionLateral('shoulder_tilt', 'Inclinación de los hombros', 'Hombros', 'ambos hombros');
final InfoMetrica _inclinacionCadera =
    _inclinacionLateral('hip_tilt', 'Inclinación de la cadera', 'Cadera (nivel)', 'ambas caderas');
final InfoMetrica _inclinacionBarra =
    _inclinacionLateral('bar_tilt', 'Inclinación de la barra', 'Barra', 'ambas muñecas (aprox. barra)');

const _desplazamientoCadera = InfoMetrica(
  clave: 'hip_shift',
  nombre: 'Cadera desplazada hacia un lado',
  nombreCorto: 'Cadera (lado)',
  unidad: '',
  tipo: TipoMetrica.bipolar,
  minimo: 0,
  maximo: 1,
  decimales: 2,
  descripcion: 'Distancia horizontal entre el centro de la cadera y el centro de los pies, '
      'en anchos de cadera. 0 = cadera centrada sobre los pies.',
);

const _separacionRodillas = InfoMetrica(
  clave: 'knee_width_ratio',
  nombre: 'Separación de rodillas / tobillos',
  nombreCorto: 'Rodillas/tobillos',
  unidad: '',
  tipo: TipoMetrica.bipolar,
  minimo: 0,
  maximo: 2,
  decimales: 2,
  descripcion: 'Distancia entre rodillas dividida por la distancia entre tobillos. 1 = '
      'igual de separadas; menos de 1 = rodillas más juntas que los pies.',
);

// --- Press de banca de perfil (2026-12-16) ------------------------------------

const _anguloCodoPerfil = InfoMetrica(
  clave: 'elbow_angle',
  nombre: 'Ángulo de codo (brazo cercano)',
  nombreCorto: 'Codo',
  unidad: '°',
  tipo: TipoMetrica.angulo,
  minimo: 0,
  maximo: 180,
  articulaciones: ['shoulder', 'elbow', 'wrist'],
  descripcion: 'Ángulo hombro–codo–muñeca del brazo que está del lado de la cámara. '
      '180° corresponde al brazo extendido.',
);

const _inclinacionAntebrazo = InfoMetrica(
  clave: 'forearm_inclination',
  nombre: 'Inclinación del antebrazo',
  nombreCorto: 'Antebrazo',
  unidad: '°',
  tipo: TipoMetrica.inclinacion,
  minimo: 0,
  maximo: 90,
  articulaciones: ['elbow', 'wrist'],
  descripcion: 'Inclinación del antebrazo (codo–muñeca) respecto a la vertical. 0° = '
      'antebrazo vertical. Se mira sobre todo en el punto más bajo.',
);

/// Variables por fotograma que se muestran para cada ejercicio, en orden. La
/// primera es la señal de segmentación del contador (`counter.signal`).
/// Clave: el ejercicio (vista predeterminada) o `ejercicio:vista`.
final Map<String, List<InfoMetrica>> metricasPorEjercicio = {
  'squat': const [_anguloRodilla, _anguloCadera, _inclinacionTronco, _profundidad],
  'deadlift': const [_anguloCadera, _anguloRodilla, _inclinacionTronco, _hombroBarra],
  'bench_press': const [_anguloCodo, _anguloCodoIzq, _anguloCodoDer, _simetria, _codoHombro],
  'squat:frontal': [
    _alturaCadera, _rodillaFrontalIzq, _rodillaFrontalDer, _inclinacionHombros, //
    _rodillaAdentro, _desplazamientoCadera,
  ],
  'deadlift:frontal': [
    _alturaCadera, _rodillaFrontalIzq, _rodillaFrontalDer, _inclinacionBarra, //
    _rodillaAdentro, _desplazamientoCadera,
  ],
  'bench_press:lateral': const [_anguloCodoPerfil, _inclinacionAntebrazo, _codoHombro],
};

/// Clave del catálogo para un ejercicio y una vista (null = predeterminada).
String claveCatalogo(String ejercicio, [String? vista]) =>
    vista == null || vista == vistaPredeterminada[ejercicio] ? ejercicio : '$ejercicio:$vista';

List<InfoMetrica> metricasDe(String ejercicio, [String? vista]) =>
    metricasPorEjercicio[claveCatalogo(ejercicio, vista)] ?? metricasPorEjercicio[ejercicio] ?? const [];

InfoMetrica? infoMetrica(String ejercicio, String clave, [String? vista]) {
  for (final m in metricasDe(ejercicio, vista)) {
    if (m.clave == clave) return m;
  }
  return null;
}

// --- Características por repetición (features.py) --------------------------

InfoMetrica _derivada(InfoMetrica base, String clave, String nombre) => InfoMetrica(
      clave: clave,
      nombre: nombre,
      nombreCorto: base.nombreCorto,
      unidad: base.unidad,
      tipo: base.tipo,
      minimo: base.minimo,
      maximo: base.maximo,
      decimales: base.decimales,
      positivo: base.positivo,
      negativo: base.negativo,
      articulaciones: base.articulaciones,
      descripcion: base.descripcion,
    );

InfoMetrica _tiempo(String clave, String nombre, String descripcion) => InfoMetrica(
      clave: clave,
      nombre: nombre,
      nombreCorto: nombre,
      unidad: 's',
      tipo: TipoMetrica.tiempo,
      minimo: 0,
      maximo: 5,
      decimales: 2,
      descripcion: descripcion,
    );

InfoMetrica _sinEje(String clave, String nombre, String unidad, String descripcion) => InfoMetrica(
      clave: clave,
      nombre: nombre,
      nombreCorto: nombre,
      unidad: unidad,
      tipo: TipoMetrica.bipolar,
      // Sin rango físico conocido: se muestra el número, sin eje.
      minimo: double.nan,
      maximo: double.nan,
      decimales: 3,
      descripcion: descripcion,
    );

final Map<String, InfoMetrica> caracteristicas = {
  'min_knee_angle': _derivada(_anguloRodilla, 'min_knee_angle', 'Ángulo mínimo de rodilla'),
  'max_depth_offset': _derivada(_profundidad, 'max_depth_offset', 'Máxima profundidad (cadera vs. rodilla)'),
  'max_trunk_inclination': _derivada(_inclinacionTronco, 'max_trunk_inclination', 'Inclinación máxima del tronco'),
  'knee_angle_start': _derivada(_anguloRodilla, 'knee_angle_start', 'Ángulo de rodilla al inicio'),
  'knee_angle_end': _derivada(_anguloRodilla, 'knee_angle_end', 'Ángulo de rodilla al final'),
  'max_hip_angle': _derivada(_anguloCadera, 'max_hip_angle', 'Ángulo máximo de cadera'),
  'knee_angle_at_lockout': _derivada(_anguloRodilla, 'knee_angle_at_lockout', 'Ángulo de rodilla en el bloqueo'),
  'hip_angle_at_lockout': _derivada(_anguloCadera, 'hip_angle_at_lockout', 'Ángulo de cadera en el bloqueo'),
  'shoulder_ahead_at_lockout':
      _derivada(_hombroBarra, 'shoulder_ahead_at_lockout', 'Hombro respecto a la muñeca en el bloqueo'),
  'min_elbow_angle': _derivada(_anguloCodo, 'min_elbow_angle', 'Ángulo mínimo de codo'),
  'elbow_angle_end': _derivada(_anguloCodo, 'elbow_angle_end', 'Ángulo de codo al final'),
  'max_elbow_below_shoulder':
      _derivada(_codoHombro, 'max_elbow_below_shoulder', 'Máximo descenso del codo respecto al hombro'),
  'max_symmetry_index': _derivada(_simetria, 'max_symmetry_index', 'Asimetría máxima entre brazos'),
  'pause_duration_s': _tiempo('pause_duration_s', 'Pausa en el pecho', 'Tiempo más largo con la muñeca inmóvil.'),
  'duration_s': _tiempo('duration_s', 'Duración', 'Desde que sale del reposo hasta que vuelve a él.'),
  'time_to_critical_point_s': _tiempo('time_to_critical_point_s', 'Hasta el punto crítico',
      'Desde que sale del reposo hasta el valor extremo de la señal.'),
  'time_from_critical_point_s': _tiempo('time_from_critical_point_s', 'Desde el punto crítico',
      'Desde el valor extremo de la señal hasta volver al reposo.'),
  'min_back_angle':
      _derivada(_anguloEspalda, 'min_back_angle', 'Alineación mínima de la espalda en el tirón'),
  'max_knee_forward':
      _derivada(_rodillaPunta, 'max_knee_forward', 'Máximo adelanto de la rodilla en el tirón'),
  'ascent_reversal': _sinEje(
      'ascent_reversal',
      'Retroceso durante la subida',
      '',
      'Mayor descenso de la barra (aprox. hombro o muñeca) mientras debía subir, '
          'en longitudes de segmento corporal. 0 = sin retroceso.'),
  ..._caracteristicasBanca,
  // Vista frontal y banca de perfil (2026-12-16).
  'min_hip_height': _derivada(_alturaCadera, 'min_hip_height', 'Altura mínima de la cadera'),
  'hip_height_at_lockout': _derivada(_alturaCadera, 'hip_height_at_lockout', 'Altura de la cadera en el bloqueo'),
  'max_knee_valgus': _derivada(_rodillaAdentro, 'max_knee_valgus', 'Máxima desviación de la rodilla hacia dentro'),
  'min_knee_width_ratio':
      _derivada(_separacionRodillas, 'min_knee_width_ratio', 'Mínima separación de rodillas / tobillos'),
  'max_shoulder_tilt': _derivada(_inclinacionHombros, 'max_shoulder_tilt', 'Inclinación máxima de los hombros'),
  'max_hip_tilt': _derivada(_inclinacionCadera, 'max_hip_tilt', 'Inclinación máxima de la cadera'),
  'max_bar_tilt': _derivada(_inclinacionBarra, 'max_bar_tilt', 'Inclinación máxima de la barra'),
  'max_hip_shift': _derivada(_desplazamientoCadera, 'max_hip_shift', 'Máximo desplazamiento lateral de la cadera'),
  'forearm_inclination_bottom':
      _derivada(_inclinacionAntebrazo, 'forearm_inclination_bottom', 'Inclinación del antebrazo en el punto bajo'),
  'bar_horizontal_travel': _desplazamiento('bar_horizontal_travel', 'Recorrido horizontal de la barra',
      'Barra (horizontal)', 'Diferencia entre la posición más hacia la cabeza y la más hacia los pies de la '
          'muñeca (aprox. barra) en la repetición, en longitudes de antebrazo. Vista de perfil.'),
};

// Press de banca: medidas de referencia sin veredicto (pies y cadera).
InfoMetrica _desplazamiento(String clave, String nombre, String corto, String descripcion) => InfoMetrica(
      clave: clave,
      nombre: nombre,
      nombreCorto: corto,
      unidad: '',
      tipo: TipoMetrica.bipolar,
      minimo: 0,
      maximo: 1,
      decimales: 2,
      descripcion: descripcion,
    );

final Map<String, InfoMetrica> _caracteristicasBanca = {
  'max_foot_rise': _desplazamiento('max_foot_rise', 'Subida máxima del pie', 'Pie (subida)',
      'Cuánto se eleva el talón (o el tobillo) respecto a su posición al inicio de la '
          'repetición, en longitudes de pierna. 0 = pie apoyado. Aproximación 2D.'),
  'max_foot_shift': _desplazamiento('max_foot_shift', 'Desplazamiento máximo del pie', 'Pie (movimiento)',
      'Cuánto se mueve el pie respecto a su posición al inicio de la repetición, en '
          'longitudes de pierna. 0 = pie quieto. Aproximación 2D.'),
  'max_hip_rise': _desplazamiento('max_hip_rise', 'Subida máxima de la cadera', 'Cadera (subida)',
      'Cuánto se eleva la cadera respecto a su posición al inicio de la repetición, en '
          'longitudes de tronco. 0 = cadera apoyada en el banco. Aproximación 2D.'),
};

InfoMetrica? infoCaracteristica(String clave) => caracteristicas[clave];

/// Característica que evalúa cada regla (espejo de `rules:` en config.yaml).
/// Solo se usa con sesiones antiguas, guardadas antes de que el servidor
/// incluyera `feature` en cada resultado.
const Map<String, String> caracteristicaDeRegla = {
  'squat_depth': 'max_depth_offset',
  'squat_lockout_start': 'knee_angle_start',
  'squat_lockout_end': 'knee_angle_end',
  'squat_no_downward_movement': 'ascent_reversal',
  'squat_trunk_inclination': 'max_trunk_inclination',
  'deadlift_knee_lockout': 'knee_angle_at_lockout',
  'deadlift_hip_lockout': 'hip_angle_at_lockout',
  'deadlift_shoulders_back': 'shoulder_ahead_at_lockout',
  'deadlift_no_downward_movement': 'ascent_reversal',
  'deadlift_rounded_back': 'min_back_angle',
  'deadlift_knees_forward': 'max_knee_forward',
  'bench_lockout': 'elbow_angle_end',
  'bench_elbow_depth': 'max_elbow_below_shoulder',
  'bench_pause': 'pause_duration_s',
  'bench_symmetry': 'max_symmetry_index',
  'bench_feet_flat': 'max_foot_rise',
  'bench_feet_still': 'max_foot_shift',
  'bench_hip_on_bench': 'max_hip_rise',
  'squat_frontal_knee_valgus': 'max_knee_valgus',
  'squat_frontal_knee_width': 'min_knee_width_ratio',
  'squat_frontal_shoulder_tilt': 'max_shoulder_tilt',
  'squat_frontal_hip_tilt': 'max_hip_tilt',
  'squat_frontal_hip_shift': 'max_hip_shift',
  'squat_frontal_depth': 'max_depth_offset',
  'deadlift_frontal_knee_valgus': 'max_knee_valgus',
  'deadlift_frontal_knee_width': 'min_knee_width_ratio',
  'deadlift_frontal_bar_tilt': 'max_bar_tilt',
  'deadlift_frontal_shoulder_tilt': 'max_shoulder_tilt',
  'deadlift_frontal_hip_shift': 'max_hip_shift',
  'deadlift_frontal_no_downward_movement': 'ascent_reversal',
  'bench_lateral_forearm_vertical': 'forearm_inclination_bottom',
  'bench_lateral_bar_path': 'bar_horizontal_travel',
};

/// Estados de la máquina del contador, en orden, con su nombre visible.
const List<(String, String)> estadosRepeticion = [
  ('reposo', 'Reposo'),
  ('en_movimiento', 'En movimiento'),
  ('zona_critica', 'Zona crítica'),
  ('bloqueo_final', 'Bloqueo final'),
];

const Map<String, String> nombresFase = {
  'desconocida': 'Sin datos',
  'estable': 'Estable',
  'excentrica': 'Excéntrica',
  'concentrica': 'Concéntrica',
};
