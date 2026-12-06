/// Inicio de sesión y registro del deportista.
///
/// Las sesiones de análisis quedan guardadas a nombre de la cuenta en el
/// servidor (base de datos de la laptop). La contraseña no se guarda en el
/// teléfono: solo el token de sesión que devuelve el servidor.
library;

import 'package:flutter/material.dart';

import '../config/ajustes_conexion.dart';
import '../red/cliente_api.dart';
import '../tema/paleta.dart';

class PantallaAcceso extends StatefulWidget {
  final AjustesConexion ajustes;
  const PantallaAcceso({super.key, required this.ajustes});

  @override
  State<PantallaAcceso> createState() => _PantallaAccesoState();
}

class _PantallaAccesoState extends State<PantallaAcceso> {
  bool _registro = false;
  bool _ocupado = false;
  bool _verContrasena = false;
  String? _error;

  final _formulario = GlobalKey<FormState>();
  final _usuario = TextEditingController();
  final _contrasena = TextEditingController();
  final _confirmar = TextEditingController();
  final _nombre = TextEditingController();
  final _anio = TextEditingController();
  final _peso = TextEditingController();
  final _categoria = TextEditingController();
  String? _sexo;
  bool _consentimiento = false;

  @override
  void initState() {
    super.initState();
    _usuario.text = widget.ajustes.usuarioDeportista;
  }

  @override
  void dispose() {
    for (final c in [_usuario, _contrasena, _confirmar, _nombre, _anio, _peso, _categoria]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _enviar() async {
    setState(() => _error = null);
    if (!_formulario.currentState!.validate()) return;
    if (_registro && !_consentimiento) {
      setState(() => _error = 'Para crear la cuenta debes aceptar el uso de tus datos.');
      return;
    }
    setState(() => _ocupado = true);
    final a = widget.ajustes;
    try {
      final AccesoDeportista acceso;
      if (_registro) {
        acceso = await registrarDeportista(a.urlBase, {
          'username': _usuario.text.trim().toLowerCase(),
          'password': _contrasena.text,
          'display_name': _nombre.text.trim(),
          'consent': true,
          if (_sexo != null) 'sex': _sexo,
          if (_anio.text.trim().isNotEmpty) 'birth_year': int.parse(_anio.text.trim()),
          if (_peso.text.trim().isNotEmpty) 'body_weight_kg': double.parse(_peso.text.trim().replaceAll(',', '.')),
          if (_categoria.text.trim().isNotEmpty) 'weight_class': _categoria.text.trim(),
        });
      } else {
        acceso = await iniciarSesion(a.urlBase, _usuario.text, _contrasena.text);
      }
      await a.guardarDeportista(acceso.token, acceso.deportista.usuario, acceso.deportista.nombre);
      if (mounted) Navigator.of(context).pop(true);
    } on ErrorCuenta catch (e) {
      if (mounted) setState(() => _error = e.mensaje);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  String? _requerido(String? v) => (v == null || v.trim().isEmpty) ? 'Obligatorio' : null;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_registro ? 'Crear cuenta' : 'Iniciar sesión')),
      body: Form(
        key: _formulario,
        child: ListView(
          padding: EdgeInsets.fromLTRB(20, 8, 20, 28 + MediaQuery.paddingOf(context).bottom),
          children: [
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('Iniciar sesión'), icon: Icon(Icons.login)),
                ButtonSegment(value: true, label: Text('Crear cuenta'), icon: Icon(Icons.person_add_alt)),
              ],
              selected: {_registro},
              onSelectionChanged: _ocupado ? null : (s) => setState(() {
                _registro = s.first;
                _error = null;
              }),
            ),
            const SizedBox(height: 18),
            Text(
              _registro
                  ? 'Tus sesiones y su análisis quedarán guardados en el equipo de análisis, a tu nombre.'
                  : 'Entra con tu cuenta para guardar tus sesiones y ver tu historial.',
              style: const TextStyle(color: textoSecundario, height: 1.4),
            ),
            const SizedBox(height: 16),
            if (_registro) ...[
              TextFormField(
                controller: _nombre,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Nombre completo', prefixIcon: Icon(Icons.badge_outlined)),
                validator: _requerido,
              ),
              const SizedBox(height: 12),
            ],
            TextFormField(
              controller: _usuario,
              autocorrect: false,
              keyboardType: TextInputType.visiblePassword,
              decoration: InputDecoration(
                labelText: 'Usuario',
                prefixIcon: const Icon(Icons.person_outline),
                helperText: _registro ? '3 a 32 caracteres: letras, números, punto o guion' : null,
              ),
              validator: (v) {
                final t = (v ?? '').trim().toLowerCase();
                if (t.isEmpty) return 'Obligatorio';
                if (_registro && !RegExp(r'^[a-z0-9._-]{3,32}$').hasMatch(t)) {
                  return 'Solo letras sin tildes, números, punto o guion (3 a 32)';
                }
                return null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _contrasena,
              obscureText: !_verContrasena,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                labelText: 'Contraseña',
                prefixIcon: const Icon(Icons.lock_outline),
                helperText: _registro ? 'Al menos 6 caracteres' : null,
                suffixIcon: IconButton(
                  tooltip: _verContrasena ? 'Ocultar' : 'Mostrar',
                  icon: Icon(_verContrasena ? Icons.visibility_off : Icons.visibility),
                  onPressed: () => setState(() => _verContrasena = !_verContrasena),
                ),
              ),
              validator: (v) {
                if ((v ?? '').isEmpty) return 'Obligatorio';
                if (_registro && v!.length < 6) return 'Al menos 6 caracteres';
                return null;
              },
            ),
            if (_registro) ...[
              const SizedBox(height: 12),
              TextFormField(
                controller: _confirmar,
                obscureText: !_verContrasena,
                autocorrect: false,
                enableSuggestions: false,
                decoration: const InputDecoration(labelText: 'Repite la contraseña', prefixIcon: Icon(Icons.lock_outline)),
                validator: (v) => v != _contrasena.text ? 'Las contraseñas no coinciden' : null,
              ),
              const SizedBox(height: 22),
              const Text('Datos del deportista (opcionales)',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
              const SizedBox(height: 4),
              const Text('Sirven para ordenar tus registros por categoría. Puedes cambiarlos después.',
                  style: TextStyle(color: textoSecundario, fontSize: 12.5)),
              const SizedBox(height: 12),
              CamposPerfil(sexo: _sexo, alCambiarSexo: (s) => setState(() => _sexo = s),
                  anio: _anio, peso: _peso, categoria: _categoria),
              const SizedBox(height: 14),
              CheckboxListTile(
                value: _consentimiento,
                onChanged: (v) => setState(() => _consentimiento = v ?? false),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: const Text('Acepto que se guarden mis datos y mis sesiones (puntos del cuerpo y '
                    'resultados, no video) para el análisis técnico y la investigación del proyecto.',
                    style: TextStyle(fontSize: 13, height: 1.35)),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(_error!, style: const TextStyle(color: colorError)),
            ],
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: _ocupado ? null : _enviar,
              icon: _ocupado
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : Icon(_registro ? Icons.person_add_alt : Icons.login),
              label: Text(_registro ? 'Crear cuenta' : 'Entrar'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Campos opcionales del perfil (registro y edición).
class CamposPerfil extends StatelessWidget {
  final String? sexo;
  final ValueChanged<String?> alCambiarSexo;
  final TextEditingController anio;
  final TextEditingController peso;
  final TextEditingController categoria;

  const CamposPerfil({
    super.key,
    required this.sexo,
    required this.alCambiarSexo,
    required this.anio,
    required this.peso,
    required this.categoria,
  });

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(spacing: 8, children: [
        for (final (valor, texto) in const [('M', 'Masculino'), ('F', 'Femenino')])
          ChoiceChip(
            label: Text(texto),
            selected: sexo == valor,
            onSelected: (s) => alCambiarSexo(s ? valor : null),
          ),
      ]),
      const SizedBox(height: 12),
      Row(children: [
        Expanded(
          child: TextFormField(
            controller: peso,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'Peso corporal', suffixText: 'kg'),
            validator: (v) {
              final t = (v ?? '').trim().replaceAll(',', '.');
              if (t.isEmpty) return null;
              final n = double.tryParse(t);
              return (n == null || n <= 20 || n >= 400) ? 'Entre 20 y 400' : null;
            },
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: TextFormField(
            controller: anio,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Año de nacimiento'),
            validator: (v) {
              final t = (v ?? '').trim();
              if (t.isEmpty) return null;
              final n = int.tryParse(t);
              return (n == null || n < 1900 || n > DateTime.now().year) ? 'Año no válido' : null;
            },
          ),
        ),
      ]),
      const SizedBox(height: 12),
      TextFormField(
        controller: categoria,
        maxLength: 16,
        decoration: const InputDecoration(
          labelText: 'Categoría de peso',
          hintText: 'p. ej. 83 o 84+',
          suffixText: 'kg',
          counterText: '',
        ),
      ),
    ]);
  }
}
