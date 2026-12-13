// Nombres visibles (copiados del catálogo de la app Android:
// mobile/lib/visualizacion/catalogo_metricas.dart y estados_regla.dart).

export const EJERCICIOS = {
  squat: 'Sentadilla',
  bench_press: 'Press de banca',
  deadlift: 'Peso muerto',
};

// Variables en vivo por ejercicio, en el orden de la app Android.
// [clave, nombre corto, unidad, decimales]
export const METRICAS = {
  squat: [
    ['knee_angle', 'Rodilla', '°', 0], ['hip_angle', 'Cadera', '°', 0],
    ['trunk_inclination', 'Tronco', '°', 0], ['depth_offset', 'Profundidad', '', 2],
  ],
  deadlift: [
    ['hip_angle', 'Cadera', '°', 0], ['knee_angle', 'Rodilla', '°', 0],
    ['trunk_inclination', 'Tronco', '°', 0], ['shoulder_ahead_of_bar', 'Hombro', '', 2],
  ],
  bench_press: [
    ['elbow_angle', 'Codo', '°', 0], ['elbow_angle_left', 'Codo izq.', '°', 0],
    ['elbow_angle_right', 'Codo der.', '°', 0], ['elbow_symmetry_index', 'Asimetría', '%', 1],
    ['elbow_below_shoulder', 'Codo/hombro', '', 2],
  ],
};

// Características por repetición: [nombre, unidad, decimales]
export const CARACTERISTICAS = {
  min_knee_angle: ['Ángulo mínimo de rodilla', '°', 0],
  max_depth_offset: ['Máxima profundidad (cadera vs. rodilla)', '', 2],
  max_trunk_inclination: ['Inclinación máxima del tronco', '°', 0],
  knee_angle_start: ['Ángulo de rodilla al inicio', '°', 0],
  knee_angle_end: ['Ángulo de rodilla al final', '°', 0],
  max_hip_angle: ['Ángulo máximo de cadera', '°', 0],
  knee_angle_at_lockout: ['Ángulo de rodilla en el bloqueo', '°', 0],
  hip_angle_at_lockout: ['Ángulo de cadera en el bloqueo', '°', 0],
  shoulder_ahead_at_lockout: ['Hombro respecto a la muñeca en el bloqueo', '', 2],
  min_elbow_angle: ['Ángulo mínimo de codo', '°', 0],
  elbow_angle_end: ['Ángulo de codo al final', '°', 0],
  max_elbow_below_shoulder: ['Máximo descenso del codo respecto al hombro', '', 2],
  max_symmetry_index: ['Asimetría máxima entre brazos', '%', 1],
  pause_duration_s: ['Pausa en el pecho', 's', 2],
  duration_s: ['Duración', 's', 2],
  time_to_critical_point_s: ['Hasta el punto crítico', 's', 2],
  time_from_critical_point_s: ['Desde el punto crítico', 's', 2],
  min_back_angle: ['Alineación mínima de la espalda en el tirón', '°', 0],
  max_knee_forward: ['Máximo adelanto de la rodilla en el tirón', '', 2],
  ascent_reversal: ['Retroceso durante la subida', '', 2],
  max_foot_rise: ['Subida máxima del pie', '', 2],
  max_foot_shift: ['Desplazamiento máximo del pie', '', 2],
  max_hip_rise: ['Subida máxima de la cadera', '', 2],
};

export const ESTADOS_REGLA = {
  cumple: ['Cumple', 'ok'],
  no_cumple: ['No cumple', 'mal'],
  no_evaluable: ['No evaluable', 'aviso'],
  no_configurado: ['Umbral pendiente', 'neutro'],
};

export const FASES = {
  desconocida: 'Sin datos', estable: 'Estable', excentrica: 'Excéntrica', concentrica: 'Concéntrica',
};

export const ESTADOS_REPETICION = [
  ['reposo', 'Reposo'], ['en_movimiento', 'En movimiento'],
  ['zona_critica', 'Zona crítica'], ['bloqueo_final', 'Bloqueo final'],
];

export const POSICION_INICIAL = {
  squat: 'de pie con las rodillas extendidas',
  bench_press: 'con los brazos extendidos sosteniendo la barra (ya fuera del soporte)',
  deadlift: 'agachado en la barra (posición de salida)',
};

export const INTERPRETACION = {
  mejora: 'Mejora', empeora: 'Empeora', sin_tendencia_clara: 'Sin tendencia clara',
  sube: 'Sube', baja: 'Baja', datos_insuficientes: 'Datos insuficientes',
};

export function formatear(valor, unidad = '', decimales = 0) {
  if (valor === null || valor === undefined || Number.isNaN(valor)) return '—';
  const u = unidad === '' ? '' : (unidad === '°' ? '°' : ` ${unidad}`);
  return `${Number(valor).toFixed(decimales)}${u}`;
}

export function textoEspera(ejercicio, esperaS) {
  const pos = POSICION_INICIAL[ejercicio] || 'en la posición inicial';
  if (esperaS > 0) {
    const s = Number.isInteger(esperaS) ? String(esperaS) : esperaS.toFixed(1);
    return `Colócate ${pos} y quédate quieto ${s} s: el conteo empieza después.`;
  }
  return `Colócate ${pos}: el conteo empieza desde esa posición.`;
}

export function fecha(iso, conHora = true) {
  if (!iso) return '—';
  // El servidor guarda en UTC; algunas fechas llegan sin zona.
  const d = new Date(/[zZ]|[+-]\d\d:?\d\d$/.test(iso) ? iso : `${iso}Z`);
  const opciones = conHora
    ? { day: 'numeric', month: 'short', year: 'numeric', hour: '2-digit', minute: '2-digit' }
    : { day: 'numeric', month: 'short', year: 'numeric' };
  return d.toLocaleString('es-EC', opciones);
}

export function porcentaje(v, decimales = 0) {
  return v === null || v === undefined ? '—' : `${(v * 100).toFixed(decimales)} %`;
}
