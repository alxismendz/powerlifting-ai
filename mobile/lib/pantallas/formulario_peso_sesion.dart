/// Formulario para anotar el peso de la barra de una sesión (complemento).
/// Devuelve el cuerpo listo para PUT /api/v1/sessions/{id}/load.
library;

import 'package:flutter/material.dart';

import '../modelos/registro_cargas.dart';

/// Convierte "82,5" o "82.5" en número; `null` si no es válido.
double? leerNumero(String s) => double.tryParse(s.trim().replaceAll(',', '.'));

String textoKg(double v) => '${v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1)} kg';

class FormularioPesoSesion extends StatefulWidget {
  /// Repeticiones que contó la sesión (se proponen por defecto).
  final int? repeticionesContadas;
  final CargaSesion? actual;
  const FormularioPesoSesion({super.key, this.repeticionesContadas, this.actual});

  @override
  State<FormularioPesoSesion> createState() => _FormularioPesoSesionState();
}

class _FormularioPesoSesionState extends State<FormularioPesoSesion> {
  final _form = GlobalKey<FormState>();
  late final _kgCtrl =
      TextEditingController(text: widget.actual == null ? '' : textoKg(widget.actual!.kg).replaceAll(' kg', ''));
  late final _repsCtrl =
      TextEditingController(text: '${widget.actual?.repeticiones ?? widget.repeticionesContadas ?? ''}');
  late final _rpeCtrl = TextEditingController(text: widget.actual?.rpe?.toString() ?? '');
  late final _notasCtrl = TextEditingController(text: widget.actual?.notas ?? '');

  @override
  void dispose() {
    for (final c in [_kgCtrl, _repsCtrl, _rpeCtrl, _notasCtrl]) {
      c.dispose();
    }
    super.dispose();
  }

  void _guardar() {
    if (!_form.currentState!.validate()) return;
    final reps = int.tryParse(_repsCtrl.text.trim());
    Navigator.pop(
        context,
        pesoSesionAJson(
          kg: leerNumero(_kgCtrl.text)!,
          // Si coincide con el conteo no se guarda como corrección.
          repeticiones: reps == widget.repeticionesContadas ? null : reps,
          rpe: leerNumero(_rpeCtrl.text),
          notas: _notasCtrl.text,
        ));
  }

  @override
  Widget build(BuildContext context) {
    const numerico = TextInputType.numberWithOptions(decimal: true);
    final contadas = widget.repeticionesContadas;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: Form(
        key: _form,
        child: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
            Text('Peso de la serie', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            TextFormField(
              key: const Key('campo_kg'),
              controller: _kgCtrl,
              keyboardType: numerico,
              autofocus: widget.actual == null,
              decoration: const InputDecoration(labelText: 'Peso de la barra (kg)'),
              validator: (v) {
                final n = leerNumero(v ?? '');
                return n == null || n <= 0 || n > 600 ? 'Escribe un peso entre 0 y 600 kg' : null;
              },
            ),
            Row(children: [
              Expanded(
                child: TextFormField(
                  key: const Key('campo_reps'),
                  controller: _repsCtrl,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                      labelText: 'Repeticiones', helperText: contadas == null ? null : 'Contadas: $contadas'),
                  validator: (v) {
                    if ((v ?? '').trim().isEmpty) return contadas == null ? 'Escribe las repeticiones' : null;
                    final n = int.tryParse(v!.trim());
                    return n == null || n < 1 || n > 50 ? 'Entre 1 y 50' : null;
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextFormField(
                  controller: _rpeCtrl,
                  keyboardType: numerico,
                  decoration: const InputDecoration(labelText: 'RPE (opcional)'),
                  validator: (v) {
                    if ((v ?? '').trim().isEmpty) return null;
                    final n = leerNumero(v!);
                    return n == null || n < 1 || n > 10 ? 'Entre 1 y 10' : null;
                  },
                ),
              ),
            ]),
            TextFormField(
              controller: _notasCtrl,
              maxLength: 200,
              decoration: const InputDecoration(labelText: 'Notas (opcional)'),
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
                key: const Key('boton_guardar_peso'),
                onPressed: _guardar,
                icon: const Icon(Icons.save),
                label: const Text('Guardar')),
          ]),
        ),
      ),
    );
  }
}
