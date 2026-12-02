/// Estados de una regla técnica (iguales a `RuleStatus` del servidor), con su
/// nombre visible, color, icono y explicación.
library;

import 'package:flutter/material.dart';

import '../tema/paleta.dart';

class EstadoRegla {
  final String id;
  final String nombre;
  final Color color;
  final IconData icono;
  final String explicacion;
  const EstadoRegla(this.id, this.nombre, this.color, this.icono, this.explicacion);
}

const List<EstadoRegla> estadosRegla = [
  EstadoRegla(
      'cumple', 'Cumple', acentoInterfaz, Icons.check_circle, 'El valor medido satisface el umbral configurado.'),
  EstadoRegla(
      'no_cumple', 'No cumple', colorError, Icons.cancel, 'El valor medido no satisface el umbral configurado.'),
  EstadoRegla('no_evaluable', 'No evaluable', colorAdvertencia, Icons.visibility_off,
      'Hay umbral, pero faltaron puntos clave visibles para medir.'),
  EstadoRegla('no_configurado', 'Umbral pendiente', textoSecundario, Icons.hourglass_empty,
      'El criterio aún no tiene umbral calibrado: se muestra la medida, sin juicio.'),
];

EstadoRegla estadoRegla(String id) => estadosRegla.firstWhere((e) => e.id == id,
    orElse: () => EstadoRegla(id, id, textoSecundario, Icons.help_outline, ''));
