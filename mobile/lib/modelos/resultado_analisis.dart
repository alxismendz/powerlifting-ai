/// Resultado que muestra la pantalla de resultados.
///
/// Todos los valores provienen del resumen que calcula el servidor: la app no
/// evalúa la técnica por su cuenta (la evaluación tiene una única fuente de
/// verdad en el backend).
library;

class ResultadoAnalisis {
  final Map<String, double> variables;
  final Map<String, String> evaluacion;
  final List<String> mensajes;

  const ResultadoAnalisis({
    this.variables = const {},
    this.evaluacion = const {},
    this.mensajes = const [],
  });
}
