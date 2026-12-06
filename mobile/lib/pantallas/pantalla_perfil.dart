/// Perfil del deportista: datos, cambio de contraseña y cierre de sesión.
library;

import 'package:flutter/material.dart';

import '../config/ajustes_conexion.dart';
import '../red/cliente_api.dart';
import '../tema/paleta.dart';
import 'pantalla_acceso.dart' show CamposPerfil;

class PantallaPerfil extends StatefulWidget {
  final AjustesConexion ajustes;
  const PantallaPerfil({super.key, required this.ajustes});

  @override
  State<PantallaPerfil> createState() => _PantallaPerfilState();
}

class _PantallaPerfilState extends State<PantallaPerfil> {
  Deportista? _perfil;
  String? _error;
  String? _aviso;
  bool _ocupado = true;

  final _formulario = GlobalKey<FormState>();
  final _nombre = TextEditingController();
  final _anio = TextEditingController();
  final _peso = TextEditingController();
  final _categoria = TextEditingController();
  final _actual = TextEditingController();
  final _nueva = TextEditingController();
  String? _sexo;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void dispose() {
    for (final c in [_nombre, _anio, _peso, _categoria, _actual, _nueva]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _cargar() async {
    final a = widget.ajustes;
    try {
      final p = await miPerfil(a.urlBase, a.tokenDeportista);
      _mostrar(p);
    } on ErrorCuenta catch (e) {
      if (e.sesionVencida) return _salir(local: true);
      if (mounted) setState(() => _error = e.mensaje);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  void _mostrar(Deportista p) {
    _perfil = p;
    _nombre.text = p.nombre;
    _anio.text = p.anioNacimiento?.toString() ?? '';
    _peso.text = p.pesoCorporalKg?.toString() ?? '';
    _categoria.text = p.categoria ?? '';
    _sexo = p.sexo;
    if (mounted) setState(() {});
  }

  Future<void> _guardar() async {
    setState(() {
      _error = null;
      _aviso = null;
    });
    if (!_formulario.currentState!.validate()) return;
    final cambios = <String, dynamic>{
      'display_name': _nombre.text.trim(),
      'sex': _sexo,
      'birth_year': _anio.text.trim().isEmpty ? null : int.parse(_anio.text.trim()),
      'body_weight_kg': _peso.text.trim().isEmpty ? null : double.parse(_peso.text.trim().replaceAll(',', '.')),
      'weight_class': _categoria.text.trim().isEmpty ? null : _categoria.text.trim(),
      if (_nueva.text.isNotEmpty) ...{'password': _nueva.text, 'current_password': _actual.text},
    };
    setState(() => _ocupado = true);
    final a = widget.ajustes;
    try {
      final (p, tokenNuevo) = await actualizarPerfil(a.urlBase, a.tokenDeportista, cambios);
      await a.guardarDeportista(tokenNuevo ?? a.tokenDeportista, p.usuario, p.nombre);
      _actual.clear();
      _nueva.clear();
      _mostrar(p);
      setState(() => _aviso = tokenNuevo != null ? 'Datos y contraseña actualizados.' : 'Datos actualizados.');
    } on ErrorCuenta catch (e) {
      if (e.sesionVencida) return _salir(local: true);
      setState(() => _error = e.mensaje);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _salir({bool local = false}) async {
    final a = widget.ajustes;
    if (!local) {
      try {
        await cerrarSesionDeportista(a.urlBase, a.tokenDeportista);
      } on ErrorCuenta {
        // Sin conexión: el token se borra igualmente del teléfono.
      }
    }
    await a.guardarDeportista('', a.usuarioDeportista, '');
    if (mounted) Navigator.of(context).pop(false);
  }

  @override
  Widget build(BuildContext context) {
    final p = _perfil;
    return Scaffold(
      appBar: AppBar(title: const Text('Mi perfil')),
      body: p == null
          ? Center(
              child: _ocupado
                  ? const CircularProgressIndicator()
                  : Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(_error ?? 'No se pudo cargar el perfil',
                          style: const TextStyle(color: colorError))))
          : Form(
              key: _formulario,
              child: ListView(
                padding: EdgeInsets.fromLTRB(20, 8, 20, 28 + MediaQuery.paddingOf(context).bottom),
                children: [
                  Row(children: [
                    const CircleAvatar(
                        radius: 24, backgroundColor: superficieElevada, child: Icon(Icons.person, color: acentoInterfaz)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(p.nombre, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                        Text('@${p.usuario} · ${p.sesiones} ${p.sesiones == 1 ? 'sesión' : 'sesiones'}',
                            style: const TextStyle(color: textoSecundario)),
                      ]),
                    ),
                  ]),
                  const SizedBox(height: 20),
                  TextFormField(
                    controller: _nombre,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(labelText: 'Nombre completo'),
                    validator: (v) => (v ?? '').trim().isEmpty ? 'Obligatorio' : null,
                  ),
                  const SizedBox(height: 12),
                  CamposPerfil(sexo: _sexo, alCambiarSexo: (s) => setState(() => _sexo = s),
                      anio: _anio, peso: _peso, categoria: _categoria),
                  const SizedBox(height: 18),
                  const Text('Cambiar contraseña (opcional)', style: TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: _actual,
                    obscureText: true,
                    decoration: const InputDecoration(labelText: 'Contraseña actual'),
                    validator: (v) => _nueva.text.isNotEmpty && (v ?? '').isEmpty ? 'Obligatoria para cambiarla' : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _nueva,
                    obscureText: true,
                    decoration: const InputDecoration(labelText: 'Contraseña nueva', helperText: 'Al menos 6 caracteres'),
                    validator: (v) => (v ?? '').isNotEmpty && v!.length < 6 ? 'Al menos 6 caracteres' : null,
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 10),
                    Text(_error!, style: const TextStyle(color: colorError)),
                  ],
                  if (_aviso != null) ...[
                    const SizedBox(height: 10),
                    Text(_aviso!, style: const TextStyle(color: acentoInterfaz)),
                  ],
                  const SizedBox(height: 18),
                  FilledButton.icon(
                    onPressed: _ocupado ? null : _guardar,
                    icon: const Icon(Icons.save_outlined),
                    label: const Text('Guardar cambios'),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _ocupado ? null : () => _salir(),
                    icon: const Icon(Icons.logout),
                    label: const Text('Cerrar sesión'),
                  ),
                ],
              ),
            ),
    );
  }
}
