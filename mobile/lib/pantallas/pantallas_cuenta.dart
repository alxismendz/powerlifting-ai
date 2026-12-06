/// Pantallas de la cuenta del deportista: inicio de sesión, registro,
/// verificación del correo, recuperación de contraseña y "Mi cuenta".
library;

import 'package:flutter/material.dart';

import '../cuenta/cliente_cuenta.dart';
import '../cuenta/sesion_cuenta.dart';
import '../tema/paleta.dart';

final _reCorreo = RegExp(r'^[^@\s]+@[^@\s]+\.[A-Za-z]{2,}$');

String? validarCorreo(String? v) =>
    v != null && _reCorreo.hasMatch(v.trim()) ? null : 'Escribe un correo válido';

String? validarContrasena(String? v) {
  final t = v ?? '';
  if (t.length < 10) return 'Mínimo 10 caracteres';
  if (!RegExp(r'[A-Za-z]').hasMatch(t) || !RegExp(r'[0-9]').hasMatch(t)) {
    return 'Combina letras y números';
  }
  return null;
}

String? _obligatorio(String? v) => (v ?? '').trim().isEmpty ? 'Campo obligatorio' : null;

String? Function(String?) _numeroEntre(double min, double max, String unidad) => (v) {
      final n = double.tryParse((v ?? '').replaceAll(',', '.'));
      if (n == null || n < min || n > max) return 'Entre ${min.round()} y ${max.round()} $unidad';
      return null;
    };

double _numero(String v) => double.parse(v.replaceAll(',', '.'));

void _avisar(BuildContext context, String texto) =>
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texto)));

Widget _espacio([double h = 12]) => SizedBox(height: h);

// --- Inicio de sesión -----------------------------------------------------------

class PantallaAcceso extends StatefulWidget {
  final ClienteCuenta cliente;
  final SesionCuenta sesion;
  const PantallaAcceso({super.key, required this.cliente, required this.sesion});

  @override
  State<PantallaAcceso> createState() => _PantallaAccesoState();
}

class _PantallaAccesoState extends State<PantallaAcceso> {
  final _form = GlobalKey<FormState>();
  late final _correo = TextEditingController(text: widget.sesion.correo);
  final _clave = TextEditingController();
  bool _ocupado = false;
  bool _verClave = false;

  @override
  void dispose() {
    _correo.dispose();
    _clave.dispose();
    super.dispose();
  }

  Future<void> _entrar() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _ocupado = true);
    final correo = _correo.text.trim().toLowerCase();
    try {
      final t = await widget.cliente.iniciarSesion(correo, _clave.text);
      final yo = await widget.cliente.miCuenta(t.acceso);
      await widget.sesion.guardarTokens(t, correo: correo, nombre: '${yo['first_name'] ?? ''}');
      if (mounted) Navigator.of(context).pop(true);
    } on ErrorCuenta catch (e) {
      if (!mounted) return;
      if (e.codigo == 403) {
        // Registro sin verificar: se envía un código nuevo y se pide.
        await widget.cliente.reenviarCodigo(correo).catchError((_) {});
        if (!mounted) return;
        final ok = await Navigator.of(context).push<bool>(MaterialPageRoute(
            builder: (_) => PantallaCodigo(cliente: widget.cliente, sesion: widget.sesion, correo: correo)));
        if (ok == true && mounted) Navigator.of(context).pop(true);
      } else {
        _avisar(context, e.mensaje);
      }
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Iniciar sesión')),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text('Entra con tu cuenta para analizar tus levantamientos y ver tu historial.',
                style: TextStyle(color: textoSecundario)),
            _espacio(16),
            TextFormField(
              controller: _correo,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              decoration: const InputDecoration(labelText: 'Correo'),
              validator: validarCorreo,
            ),
            _espacio(),
            TextFormField(
              controller: _clave,
              obscureText: !_verClave,
              autofillHints: const [AutofillHints.password],
              decoration: InputDecoration(
                labelText: 'Contraseña',
                suffixIcon: IconButton(
                  icon: Icon(_verClave ? Icons.visibility_off : Icons.visibility),
                  onPressed: () => setState(() => _verClave = !_verClave),
                ),
              ),
              validator: _obligatorio,
            ),
            _espacio(20),
            FilledButton(onPressed: _ocupado ? null : _entrar, child: const Text('Entrar')),
            _espacio(),
            OutlinedButton(
              onPressed: _ocupado
                  ? null
                  : () async {
                      final ok = await Navigator.of(context).push<bool>(MaterialPageRoute(
                          builder: (_) => PantallaRegistro(cliente: widget.cliente, sesion: widget.sesion)));
                      if (ok == true && context.mounted) Navigator.of(context).pop(true);
                    },
              child: const Text('Crear cuenta'),
            ),
            TextButton(
              onPressed: _ocupado
                  ? null
                  : () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => PantallaRecuperar(cliente: widget.cliente, correo: _correo.text.trim()))),
              child: const Text('Olvidé mi contraseña'),
            ),
          ],
        ),
      ),
    );
  }
}

// --- Registro -------------------------------------------------------------------

class PantallaRegistro extends StatefulWidget {
  final ClienteCuenta cliente;
  final SesionCuenta sesion;
  const PantallaRegistro({super.key, required this.cliente, required this.sesion});

  @override
  State<PantallaRegistro> createState() => _PantallaRegistroState();
}

class _PantallaRegistroState extends State<PantallaRegistro> {
  final _form = GlobalKey<FormState>();
  final _nombre = TextEditingController();
  final _apellido = TextEditingController();
  final _correo = TextEditingController();
  final _telefono = TextEditingController();
  final _clave = TextEditingController();
  final _clave2 = TextEditingController();
  final _estatura = TextEditingController();
  final _peso = TextEditingController();
  final _club = TextEditingController();
  DateTime? _nacimiento;
  String? _sexo;
  String _modalidad = 'raw';
  bool _consiento = false;
  bool _consientoInvestigacion = false;
  bool _ocupado = false;
  late final Future<String> _textoConsentimiento = widget.cliente.textoConsentimiento();

  @override
  void dispose() {
    for (final c in [_nombre, _apellido, _correo, _telefono, _clave, _clave2, _estatura, _peso, _club]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _elegirFecha() async {
    final hoy = DateTime.now();
    final f = await showDatePicker(
      context: context,
      initialDate: _nacimiento ?? DateTime(hoy.year - 20),
      firstDate: DateTime(hoy.year - 100),
      lastDate: DateTime(hoy.year - 10, hoy.month, hoy.day),
      helpText: 'Fecha de nacimiento',
    );
    if (f != null) setState(() => _nacimiento = f);
  }

  Future<void> _registrar() async {
    final valido = _form.currentState!.validate();
    if (_nacimiento == null || _sexo == null) {
      _avisar(context, 'Indica tu fecha de nacimiento y tu sexo de competencia');
      return;
    }
    if (!valido) return;
    if (!_consiento) {
      _avisar(context, 'Debes aceptar el tratamiento de datos para registrarte');
      return;
    }
    setState(() => _ocupado = true);
    final correo = _correo.text.trim().toLowerCase();
    try {
      await widget.cliente.registrar(
        nombre: _nombre.text.trim(),
        apellido: _apellido.text.trim(),
        correo: correo,
        telefono: _telefono.text,
        contrasena: _clave.text,
        consentimiento: _consiento,
        consentimientoInvestigacion: _consientoInvestigacion,
        perfil: PerfilDeportista(
          fechaNacimiento: _nacimiento!,
          sexo: _sexo!,
          estaturaCm: _numero(_estatura.text),
          modalidad: _modalidad,
          club: _club.text,
        ),
        pesoKg: _numero(_peso.text),
      );
      if (!mounted) return;
      final ok = await Navigator.of(context).push<bool>(MaterialPageRoute(
          builder: (_) => PantallaCodigo(
              cliente: widget.cliente, sesion: widget.sesion, correo: correo, nombre: _nombre.text.trim())));
      if (ok == true && mounted) Navigator.of(context).pop(true);
    } on ErrorCuenta catch (e) {
      if (mounted) _avisar(context, e.mensaje);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final n = _nacimiento;
    return Scaffold(
      appBar: AppBar(title: const Text('Crear cuenta')),
      body: Form(
        key: _form,
        child: ListView(
          padding: EdgeInsets.fromLTRB(16, 8, 16, 28 + MediaQuery.paddingOf(context).bottom),
          children: [
            const Text('Datos personales', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
            _espacio(),
            TextFormField(controller: _nombre, decoration: const InputDecoration(labelText: 'Nombre'),
                textCapitalization: TextCapitalization.words, validator: _obligatorio),
            _espacio(),
            TextFormField(controller: _apellido, decoration: const InputDecoration(labelText: 'Apellido'),
                textCapitalization: TextCapitalization.words, validator: _obligatorio),
            _espacio(),
            TextFormField(controller: _correo, keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(labelText: 'Correo (te enviaremos un código)'),
                validator: validarCorreo),
            _espacio(),
            TextFormField(controller: _telefono, keyboardType: TextInputType.phone,
                decoration: const InputDecoration(labelText: 'Teléfono (opcional)', hintText: '+593 99 123 4567')),
            _espacio(),
            TextFormField(controller: _clave, obscureText: true,
                decoration: const InputDecoration(labelText: 'Contraseña', helperText: 'Mínimo 10 caracteres, con letras y números'),
                validator: validarContrasena),
            _espacio(),
            TextFormField(controller: _clave2, obscureText: true,
                decoration: const InputDecoration(labelText: 'Repite la contraseña'),
                validator: (v) => v == _clave.text ? null : 'Las contraseñas no coinciden'),
            _espacio(22),
            const Text('Datos de competencia', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
            _espacio(),
            OutlinedButton.icon(
              onPressed: _elegirFecha,
              icon: const Icon(Icons.cake_outlined),
              label: Text(n == null
                  ? 'Fecha de nacimiento'
                  : 'Nacimiento: ${n.day.toString().padLeft(2, '0')}/${n.month.toString().padLeft(2, '0')}/${n.year}'),
            ),
            _espacio(),
            const Text('Sexo de competencia', style: TextStyle(color: textoSecundario)),
            const SizedBox(height: 6),
            SegmentedButton<String>(
              emptySelectionAllowed: true,
              segments: const [
                ButtonSegment(value: 'F', label: Text('Femenino')),
                ButtonSegment(value: 'M', label: Text('Masculino')),
              ],
              selected: {if (_sexo != null) _sexo!},
              onSelectionChanged: (s) => setState(() => _sexo = s.isEmpty ? null : s.first),
            ),
            _espacio(),
            Row(children: [
              Expanded(
                child: TextFormField(controller: _estatura,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Estatura (cm)'),
                    validator: _numeroEntre(100, 230, 'cm')),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextFormField(controller: _peso,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Peso corporal (kg)'),
                    validator: _numeroEntre(30, 250, 'kg')),
              ),
            ]),
            _espacio(),
            DropdownButtonFormField<String>(
              initialValue: _modalidad,
              decoration: const InputDecoration(labelText: 'Modalidad'),
              items: const [
                DropdownMenuItem(value: 'raw', child: Text('Raw (sin equipo de soporte)')),
                DropdownMenuItem(value: 'equipado', child: Text('Equipado')),
              ],
              onChanged: (v) => setState(() => _modalidad = v ?? 'raw'),
            ),
            _espacio(),
            TextFormField(controller: _club, decoration: const InputDecoration(labelText: 'Club o federación (opcional)')),
            _espacio(22),
            const Text('Protección de tus datos', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
            _espacio(8),
            FutureBuilder<String>(
              future: _textoConsentimiento,
              builder: (_, s) => Text(
                s.data ?? (s.hasError ? 'No se pudo cargar el texto del consentimiento.' : 'Cargando…'),
                style: const TextStyle(color: textoSecundario, fontSize: 13, height: 1.4),
              ),
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: _consiento,
              onChanged: (v) => setState(() => _consiento = v ?? false),
              title: const Text('Acepto el tratamiento de mis datos para recibir retroalimentación técnica (obligatorio)'),
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: _consientoInvestigacion,
              onChanged: (v) => setState(() => _consientoInvestigacion = v ?? false),
              title: const Text('Autorizo el uso anónimo de mis resultados en la investigación de tesis (opcional)'),
            ),
            _espacio(),
            FilledButton(onPressed: _ocupado ? null : _registrar, child: const Text('Crear cuenta')),
          ],
        ),
      ),
    );
  }
}

// --- Código de verificación ----------------------------------------------------------

class PantallaCodigo extends StatefulWidget {
  final ClienteCuenta cliente;
  final SesionCuenta sesion;
  final String correo;
  final String nombre;
  const PantallaCodigo(
      {super.key, required this.cliente, required this.sesion, required this.correo, this.nombre = ''});

  @override
  State<PantallaCodigo> createState() => _PantallaCodigoState();
}

class _PantallaCodigoState extends State<PantallaCodigo> {
  final _codigo = TextEditingController();
  bool _ocupado = false;

  @override
  void dispose() {
    _codigo.dispose();
    super.dispose();
  }

  Future<void> _verificar() async {
    final c = _codigo.text.trim();
    if (!RegExp(r'^[0-9]{6}$').hasMatch(c)) {
      _avisar(context, 'El código tiene 6 dígitos');
      return;
    }
    setState(() => _ocupado = true);
    try {
      final t = await widget.cliente.verificar(widget.correo, c);
      var nombre = widget.nombre;
      if (nombre.isEmpty) {
        nombre = '${(await widget.cliente.miCuenta(t.acceso))['first_name'] ?? ''}';
      }
      await widget.sesion.guardarTokens(t, correo: widget.correo, nombre: nombre);
      if (mounted) Navigator.of(context).pop(true);
    } on ErrorCuenta catch (e) {
      if (mounted) _avisar(context, e.mensaje);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Verifica tu correo')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Escribe el código de 6 dígitos que enviamos a ${widget.correo}. '
              'Si no lo ves, revisa la carpeta de spam.',
              style: const TextStyle(color: textoSecundario)),
          _espacio(16),
          TextField(
            controller: _codigo,
            keyboardType: TextInputType.number,
            maxLength: 6,
            autofillHints: const [AutofillHints.oneTimeCode],
            decoration: const InputDecoration(labelText: 'Código', counterText: ''),
          ),
          _espacio(),
          FilledButton(onPressed: _ocupado ? null : _verificar, child: const Text('Verificar')),
          TextButton(
            onPressed: _ocupado
                ? null
                : () async {
                    await widget.cliente.reenviarCodigo(widget.correo).catchError((_) {});
                    if (context.mounted) _avisar(context, 'Te enviamos un código nuevo');
                  },
            child: const Text('Enviar otro código'),
          ),
        ],
      ),
    );
  }
}

// --- Recuperar contraseña -------------------------------------------------------------

class PantallaRecuperar extends StatefulWidget {
  final ClienteCuenta cliente;
  final String correo;
  const PantallaRecuperar({super.key, required this.cliente, this.correo = ''});

  @override
  State<PantallaRecuperar> createState() => _PantallaRecuperarState();
}

class _PantallaRecuperarState extends State<PantallaRecuperar> {
  final _form = GlobalKey<FormState>();
  late final _correo = TextEditingController(text: widget.correo);
  final _codigo = TextEditingController();
  final _clave = TextEditingController();
  bool _codigoEnviado = false;
  bool _ocupado = false;

  @override
  void dispose() {
    _correo.dispose();
    _codigo.dispose();
    _clave.dispose();
    super.dispose();
  }

  Future<void> _accion() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _ocupado = true);
    final correo = _correo.text.trim().toLowerCase();
    try {
      if (!_codigoEnviado) {
        await widget.cliente.olvideContrasena(correo);
        setState(() => _codigoEnviado = true);
      } else {
        await widget.cliente.restablecerContrasena(correo, _codigo.text.trim(), _clave.text);
        if (!mounted) return;
        _avisar(context, 'Contraseña actualizada. Inicia sesión.');
        Navigator.of(context).pop();
      }
    } on ErrorCuenta catch (e) {
      if (mounted) _avisar(context, e.mensaje);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Recuperar contraseña')),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              controller: _correo,
              enabled: !_codigoEnviado,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(labelText: 'Correo de tu cuenta'),
              validator: validarCorreo,
            ),
            if (_codigoEnviado) ...[
              _espacio(),
              const Text('Si el correo está registrado, te enviamos un código.',
                  style: TextStyle(color: textoSecundario)),
              _espacio(),
              TextFormField(
                controller: _codigo,
                keyboardType: TextInputType.number,
                maxLength: 6,
                decoration: const InputDecoration(labelText: 'Código', counterText: ''),
                validator: (v) => RegExp(r'^[0-9]{6}$').hasMatch(v ?? '') ? null : '6 dígitos',
              ),
              _espacio(),
              TextFormField(
                controller: _clave,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'Contraseña nueva'),
                validator: validarContrasena,
              ),
            ],
            _espacio(20),
            FilledButton(
              onPressed: _ocupado ? null : _accion,
              child: Text(_codigoEnviado ? 'Cambiar contraseña' : 'Enviar código'),
            ),
          ],
        ),
      ),
    );
  }
}

// --- Mi cuenta ------------------------------------------------------------------

class PantallaMiCuenta extends StatefulWidget {
  final ClienteCuenta cliente;
  final SesionCuenta sesion;
  const PantallaMiCuenta({super.key, required this.cliente, required this.sesion});

  @override
  State<PantallaMiCuenta> createState() => _PantallaMiCuentaState();
}

class _PantallaMiCuentaState extends State<PantallaMiCuenta> {
  late Future<Map<String, dynamic>> _datos = _cargar();

  Future<String> _token() async {
    final t = await widget.sesion.tokenVigente(widget.cliente);
    if (t == null) throw const ErrorCuenta(401, 'Tu sesión venció. Inicia sesión de nuevo.');
    return t;
  }

  Future<Map<String, dynamic>> _cargar() async => widget.cliente.miCuenta(await _token());

  Future<void> _actualizarPeso() async {
    final c = TextEditingController();
    final peso = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Peso corporal de hoy'),
        content: TextField(
          controller: c,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: 'kg'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, double.tryParse(c.text.replaceAll(',', '.'))),
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
    c.dispose();
    if (peso == null) return;
    if (peso < 30 || peso > 250) {
      if (mounted) _avisar(context, 'El peso debe estar entre 30 y 250 kg');
      return;
    }
    try {
      await widget.cliente.registrarPeso(await _token(), peso);
      setState(() => _datos = _cargar());
    } on ErrorCuenta catch (e) {
      if (mounted) _avisar(context, e.mensaje);
    }
  }

  Future<void> _cerrarSesion() async {
    try {
      await widget.cliente.cerrarSesion(await _token());
    } on ErrorCuenta {
      // Aunque el servidor no responda, el teléfono olvida la sesión.
    }
    await widget.sesion.olvidar();
    if (mounted) Navigator.of(context).pop(false);
  }

  Future<void> _eliminar() async {
    final c = TextEditingController();
    final clave = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eliminar mi cuenta'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('Se borrarán tu cuenta, tus datos y todas tus sesiones. No se puede deshacer.'),
          _espacio(),
          TextField(controller: c, obscureText: true,
              decoration: const InputDecoration(labelText: 'Escribe tu contraseña para confirmar')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: colorError),
            onPressed: () => Navigator.pop(ctx, c.text),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    c.dispose();
    if (clave == null || clave.isEmpty) return;
    try {
      await widget.cliente.eliminarCuenta(await _token(), clave);
      await widget.sesion.olvidar();
      if (!mounted) return;
      _avisar(context, 'Tu cuenta y tus datos fueron eliminados');
      Navigator.of(context).pop(false);
    } on ErrorCuenta catch (e) {
      if (mounted) _avisar(context, e.mensaje);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Mi cuenta')),
      body: FutureBuilder<Map<String, dynamic>>(
        future: _datos,
        builder: (context, s) {
          if (s.hasError) {
            return Padding(
              padding: const EdgeInsets.all(16),
              child: Column(children: [
                Text('${s.error}'),
                _espacio(),
                OutlinedButton(onPressed: _cerrarSesion, child: const Text('Cerrar sesión')),
              ]),
            );
          }
          if (!s.hasData) return const Center(child: CircularProgressIndicator());
          final d = s.data!;
          final p = (d['profile'] as Map<String, dynamic>?) ?? {};
          String fila(Object? v, [String sufijo = '']) => v == null ? '—' : '$v$sufijo';
          final filas = <(String, String)>[
            ('Nombre', '${d['first_name']} ${d['last_name']}'),
            ('Correo', fila(d['email'])),
            ('Teléfono', fila(d['phone'])),
            ('Edad', fila(p['age'], ' años')),
            ('Sexo de competencia', p['sex'] == 'F' ? 'Femenino' : p['sex'] == 'M' ? 'Masculino' : '—'),
            ('Estatura', fila(p['height_cm'], ' cm')),
            ('Peso corporal', fila(d['weight_kg'], ' kg')),
            ('Modalidad', p['modality'] == 'equipado' ? 'Equipado' : 'Raw'),
            ('Club', fila(p['club'])),
            ('Uso en la investigación', d['research_consent'] == true ? 'Autorizado' : 'No autorizado'),
          ];
          return ListView(
            padding: EdgeInsets.fromLTRB(16, 8, 16, 28 + MediaQuery.paddingOf(context).bottom),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    children: [
                      for (final (k, v) in filas)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 5),
                          child: Row(children: [
                            Expanded(child: Text(k, style: const TextStyle(color: textoSecundario))),
                            Flexible(child: Text(v, textAlign: TextAlign.right)),
                          ]),
                        ),
                    ],
                  ),
                ),
              ),
              _espacio(),
              const Text(
                'La categoría de peso y de edad se mostrará cuando se confirme la edición del '
                'reglamento que usa el sistema.',
                style: TextStyle(color: textoSecundario, fontSize: 12),
              ),
              _espacio(16),
              FilledButton.icon(onPressed: _actualizarPeso, icon: const Icon(Icons.monitor_weight_outlined),
                  label: const Text('Actualizar peso corporal')),
              _espacio(),
              OutlinedButton.icon(onPressed: _cerrarSesion, icon: const Icon(Icons.logout),
                  label: const Text('Cerrar sesión')),
              _espacio(24),
              TextButton(
                onPressed: _eliminar,
                style: TextButton.styleFrom(foregroundColor: colorError),
                child: const Text('Eliminar mi cuenta y mis datos'),
              ),
            ],
          );
        },
      ),
    );
  }
}
