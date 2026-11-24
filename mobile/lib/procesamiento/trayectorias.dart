/// Seguimiento de trayectorias de puntos clave a lo largo del tiempo.
/// Pendiente de uso en fases posteriores del proyecto (ver
/// `procesamiento/trayectorias.py` en la versión de escritorio).
library;

import 'dart:collection';

class PuntoTrayectoria {
  final double x;
  final double y;
  const PuntoTrayectoria(this.x, this.y);
}

class RastreadorTrayectoria {
  final int longitudMaxima;
  final Queue<PuntoTrayectoria> historial = Queue<PuntoTrayectoria>();

  RastreadorTrayectoria({this.longitudMaxima = 150});

  void registrar(double x, double y) {
    historial.addLast(PuntoTrayectoria(x, y));
    while (historial.length > longitudMaxima) {
      historial.removeFirst();
    }
  }

  void reiniciar() => historial.clear();
}
