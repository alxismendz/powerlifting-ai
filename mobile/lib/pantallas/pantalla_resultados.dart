/// Pantalla de resultados: muestra las variables cinemáticas calculadas,
/// su evaluación técnica y los mensajes de retroalimentación producidos por
/// el analizador del ejercicio seleccionado.
///
/// Equivalente móvil de `interfaz/resultados.py` en la versión de
/// escritorio (allí, un panel embebido; aquí, una pantalla independiente,
/// más apropiada para el tamaño de una pantalla de teléfono).
library;

import 'package:flutter/material.dart';

import '../ejercicios/analizador_base.dart';

class PantallaResultados extends StatelessWidget {
  final String nombreEjercicio;
  final ResultadoAnalisis resultado;

  const PantallaResultados({
    super.key,
    required this.nombreEjercicio,
    required this.resultado,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Resultados — $nombreEjercicio')),
      body: ListView(
        padding: const EdgeInsets.all(16.0),
        children: [
          if (resultado.mensajes.isNotEmpty) ...[
            Text('Mensajes', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            ...resultado.mensajes.map((m) => Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12.0),
                    child: Text(m),
                  ),
                )),
            const SizedBox(height: 16),
          ],
          if (resultado.variables.isNotEmpty) ...[
            Text('Variables calculadas', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            ..._filasTabla(resultado.variables.map(
              (clave, valor) => MapEntry(clave, valor.toStringAsFixed(1)),
            )),
            const SizedBox(height: 16),
          ],
          if (resultado.evaluacion.isNotEmpty) ...[
            Text('Evaluación técnica', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            ..._filasTabla(resultado.evaluacion),
          ],
        ],
      ),
    );
  }

  List<Widget> _filasTabla(Map<String, String> datos) {
    return datos.entries
        .map((e) => ListTile(
              dense: true,
              title: Text(e.key),
              trailing: Text(e.value, style: const TextStyle(fontWeight: FontWeight.bold)),
            ))
        .toList();
  }
}
