/// Registro en el teléfono de las variables que devuelve el servidor durante
/// una sesión, para dibujar su evolución y el rango de movimiento observado.
///
/// Solo guarda los valores recibidos: no calcula ni evalúa nada nuevo. Los
/// huecos (fotogramas sin persona o sin la articulación visible) se guardan
/// como `null` para que la gráfica los muestre como cortes y no los invente.
library;

class MuestraMetricas {
  /// Segundos desde el primer fotograma de la sesión (reloj del teléfono).
  final double t;
  final Map<String, double?> valores;
  final String fase;
  const MuestraMetricas(this.t, this.valores, this.fase);
}

class RangoObservado {
  final double minimo;
  final double maximo;
  final int muestras;
  const RangoObservado(this.minimo, this.maximo, this.muestras);
}

class RegistroSesion {
  /// Límite de muestras en memoria (unos 40 min a 8 fps). Al superarlo se
  /// descarta la mitad más antigua para no crecer sin límite.
  final int capacidad;
  final List<MuestraMetricas> _muestras = [];
  int? _tsInicialMs;
  int _ultimoTsMs = -1;
  int fotogramas = 0;
  int fotogramasConPersona = 0;

  RegistroSesion({this.capacidad = 20000});

  /// Instante de captura del primer fotograma en segundos del reloj del
  /// teléfono: convierte los tiempos de las repeticiones del servidor
  /// (`start_t`, `turn_t`, `end_t`) al eje de la gráfica.
  double? get t0S => _tsInicialMs == null ? null : _tsInicialMs! / 1000.0;

  List<MuestraMetricas> get muestras => List.unmodifiable(_muestras);
  bool get vacio => _muestras.isEmpty;
  double get duracionS => _muestras.isEmpty ? 0 : _muestras.last.t - _muestras.first.t;

  /// Añade el resultado de un fotograma. Ignora fotogramas repetidos o fuera
  /// de orden (el `ts` es el instante de captura en el teléfono, en ms).
  void agregar({required int tsMs, required bool detectado, required Map<String, double?> metricas, String fase = ''}) {
    if (tsMs <= _ultimoTsMs) return;
    _ultimoTsMs = tsMs;
    _tsInicialMs ??= tsMs;
    fotogramas++;
    if (detectado) fotogramasConPersona++;
    _muestras.add(MuestraMetricas((tsMs - _tsInicialMs!) / 1000.0, Map.of(metricas), fase));
    if (_muestras.length > capacidad) _muestras.removeRange(0, _muestras.length - capacidad ~/ 2);
  }

  /// Serie (t, valor) de una variable; `null` donde no hubo dato.
  List<(double, double?)> serie(String clave, {double? desdeT}) => [
        for (final m in _muestras)
          if (desdeT == null || m.t >= desdeT) (m.t, m.valores[clave]),
      ];

  /// Mínimo y máximo recibidos para la variable, o `null` si nunca llegó.
  RangoObservado? rango(String clave) {
    double? mn, mx;
    var n = 0;
    for (final m in _muestras) {
      final v = m.valores[clave];
      if (v == null || v.isNaN) continue;
      n++;
      mn = mn == null || v < mn ? v : mn;
      mx = mx == null || v > mx ? v : mx;
    }
    return n == 0 ? null : RangoObservado(mn!, mx!, n);
  }

  /// Fracción de fotogramas en que llegó la variable (cobertura de la vista).
  double cobertura(String clave) {
    if (_muestras.isEmpty) return 0;
    final n = _muestras.where((m) => m.valores[clave] != null).length;
    return n / _muestras.length;
  }
}
