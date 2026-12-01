/// Cola de un solo fotograma para solapar la conversión a JPEG con la espera
/// de la respuesta del servidor.
///
/// Antes (etapa 6) el ciclo era estrictamente secuencial: esperar respuesta →
/// esperar el siguiente fotograma de la cámara → convertir a JPEG (~55–70 ms
/// medidos en el Redmi 13) → enviar → esperar respuesta (~30 ms). Con eso se
/// medían 5,5–7 FPS aunque el servidor solo tarda ~14 ms.
///
/// Ahora el siguiente fotograma se convierte mientras el anterior está en
/// vuelo y queda guardado aquí; se envía en cuanto llega la respuesta. Se
/// mantiene un solo fotograma en vuelo (el control de flujo y la
/// correspondencia por `seq` no cambian) y como máximo uno en espera. Un
/// fotograma en espera demasiado antiguo se descarta para no mostrar
/// resultados atrasados.
library;

import 'dart:typed_data';

class FotogramaListo {
  final Uint8List jpeg;
  final int rotacion;

  /// Momento de captura (ms del reloj de la sesión).
  final int tsMs;
  final double conversionMs;

  const FotogramaListo({
    required this.jpeg,
    required this.rotacion,
    required this.tsMs,
    required this.conversionMs,
  });
}

class ColaFotograma {
  /// Intervalo mínimo entre capturas (límite de FPS de los ajustes).
  final int intervaloMinimoMs;

  /// Edad máxima de un fotograma en espera antes de descartarlo.
  final int edadMaximaMs;

  ColaFotograma({required int fpsMaximo, this.edadMaximaMs = 250})
      : intervaloMinimoMs = 1000 ~/ (fpsMaximo < 1 ? 1 : fpsMaximo);

  FotogramaListo? _enEspera;
  bool _convirtiendo = false;
  int _ultimaCapturaMs = -1 << 30;
  int descartados = 0;
  int _generacion = 0;

  /// Cambia con [vaciar] (p. ej. al cambiar de cámara). Una conversión que
  /// empezó con otra generación se descarta al terminar.
  int get generacion => _generacion;

  bool get hayEnEspera => _enEspera != null;

  /// ¿Conviene empezar a convertir el fotograma de la cámara que acaba de
  /// llegar? Si devuelve `true`, queda marcado como "convirtiendo".
  bool empezarCaptura(int ahoraMs) {
    if (_convirtiendo || _enEspera != null) return false;
    if (ahoraMs - _ultimaCapturaMs < intervaloMinimoMs) return false;
    _convirtiendo = true;
    _ultimaCapturaMs = ahoraMs;
    return true;
  }

  /// Guarda el fotograma convertido (o nada, si la conversión falló).
  /// [generacion] es la que había al empezar la captura.
  void terminarCaptura(FotogramaListo? f, {required int generacion}) {
    _convirtiendo = false;
    if (f == null) return;
    if (generacion != _generacion) {
      descartados++;
      return;
    }
    _enEspera = f;
  }

  /// Entrega el fotograma en espera si sigue siendo reciente; si es demasiado
  /// antiguo lo descarta y devuelve `null`.
  FotogramaListo? tomar(int ahoraMs) {
    final f = _enEspera;
    if (f == null) return null;
    _enEspera = null;
    if (ahoraMs - f.tsMs > edadMaximaMs) {
      descartados++;
      return null;
    }
    return f;
  }

  /// Vuelve a poner en espera un fotograma que no se pudo enviar.
  void devolver(FotogramaListo f) {
    _enEspera ??= f;
  }

  void vaciar() {
    _enEspera = null;
    _generacion++;
  }
}
