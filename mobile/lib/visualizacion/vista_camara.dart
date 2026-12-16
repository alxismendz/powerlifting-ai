/// Comprobación de la vista de la cámara (aviso, no criterio técnico).
///
/// Usa la relación del protocolo `docs/09`:
/// `r = ancho de hombros / longitud del torso` (distancia 2D entre hombros
/// dividida entre la distancia del punto medio de hombros al de caderas).
/// De perfil los hombros se superponen y `r` es pequeño; de frente es grande.
///
/// El límite 0,35 es **provisional**: salió de sesiones de desarrollo de una
/// sola persona en sentadilla (lateral ≈ 0,1–0,25; diagonal 0,62; frontal
/// 0,7–1,1). Aquí solo sirve para avisar cómo colocar el teléfono; no cambia
/// el conteo ni las reglas.
library;

import 'dart:math' as math;

import '../red/protocolo.dart';

/// Límite provisional de vista lateral (docs/09).
const double limiteVistaLateral = 0.35;

/// Ejercicios para los que se recomienda vista lateral. En press de banca la
/// vista sigue por definir, así que no se avisa.
const Set<String> ejerciciosVistaLateral = {'squat', 'deadlift'};

/// Relación `r` de un fotograma, o `null` si falta algún punto del torso.
/// Las coordenadas llegan normalizadas (0-1), así que se escalan con el
/// tamaño de la imagen para no deformar las distancias.
double? relacionVista(Map<String, PuntoRemoto> puntos, double ancho, double alto) {
  final hi = puntos['left_shoulder'], hd = puntos['right_shoulder'];
  final ci = puntos['left_hip'], cd = puntos['right_hip'];
  if (hi == null || hd == null || ci == null || cd == null || ancho <= 0 || alto <= 0) return null;
  double dist(double x1, double y1, double x2, double y2) =>
      math.sqrt(math.pow((x1 - x2) * ancho, 2) + math.pow((y1 - y2) * alto, 2));
  final hombros = dist(hi.x, hi.y, hd.x, hd.y);
  final torso = dist((hi.x + hd.x) / 2, (hi.y + hd.y) / 2, (ci.x + cd.x) / 2, (ci.y + cd.y) / 2);
  if (torso <= 0) return null;
  return hombros / torso;
}

enum EstadoVista { sinDatos, lateral, noLateral }

/// Mediana de `r` en los últimos segundos (ventana móvil).
class MonitorVista {
  final double ventanaS;
  final int minimoMuestras;
  final List<(double, double)> _muestras = [];

  MonitorVista({this.ventanaS = 3.0, this.minimoMuestras = 5});

  void agregar(double tS, double? r) {
    if (r != null && r.isFinite) _muestras.add((tS, r));
    _muestras.removeWhere((m) => tS - m.$1 > ventanaS);
  }

  double? get mediana {
    if (_muestras.length < minimoMuestras) return null;
    final v = _muestras.map((m) => m.$2).toList()..sort();
    final n = v.length;
    return n.isOdd ? v[n ~/ 2] : (v[n ~/ 2 - 1] + v[n ~/ 2]) / 2;
  }

  EstadoVista get estado {
    final m = mediana;
    if (m == null) return EstadoVista.sinDatos;
    return m <= limiteVistaLateral ? EstadoVista.lateral : EstadoVista.noLateral;
  }
}

/// Aviso si la cámara no parece estar en la vista elegida, o `null`.
///
/// Solo en sentadilla y peso muerto (de pie). En press de banca la persona
/// está acostada y la relación `r` no distingue las vistas, así que no se avisa.
String? avisoVista(String ejercicio, String vista, MonitorVista monitor) {
  if (!ejerciciosVistaLateral.contains(ejercicio)) return null;
  final r = monitor.mediana;
  final estado = monitor.estado;
  if (r == null) return null;
  final limite = limiteVistaLateral.toStringAsFixed(2);
  if (vista == 'lateral' && estado == EstadoVista.noLateral) {
    return 'La cámara no parece estar de perfil (r = ${r.toStringAsFixed(2)} > $limite, límite provisional). '
        'Colócala a un lado de la persona para verla de perfil, o elige la vista "De frente".';
  }
  if (vista == 'frontal' && estado == EstadoVista.lateral) {
    return 'La cámara no parece estar de frente (r = ${r.toStringAsFixed(2)} ≤ $limite, límite provisional). '
        'Colócala delante de la persona, o elige la vista "De perfil".';
  }
  return null;
}

/// Posición inicial que espera el contador, por ejercicio.
const Map<String, String> posicionInicial = {
  'squat': 'de pie con las rodillas extendidas',
  'bench_press': 'con los brazos extendidos sosteniendo la barra (ya fuera del soporte)',
  'deadlift': 'agachado en la barra (posición de salida)',
};

/// Texto que se muestra mientras el contador espera (`rep_state == "esperando"`).
String textoEspera(String ejercicio, double esperaS) {
  final pos = posicionInicial[ejercicio] ?? 'en la posición inicial';
  if (esperaS > 0) {
    final s = esperaS == esperaS.roundToDouble() ? esperaS.toStringAsFixed(0) : esperaS.toStringAsFixed(1);
    return 'Colócate $pos y quédate quieto $s s: el conteo empieza después.';
  }
  return 'Colócate $pos: el conteo empieza desde esa posición.';
}
