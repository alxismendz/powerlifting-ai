import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:powerlifting_ai_movil/config/ajustes_conexion.dart';
import 'package:powerlifting_ai_movil/pantallas/pantalla_acceso.dart';
import 'package:powerlifting_ai_movil/red/cliente_api.dart';

void main() {
  test('perfil del deportista desde el servidor', () {
    final d = Deportista.desdeJson({
      'id': 'u1', 'username': 'ana', 'display_name': 'Ana', 'sex': 'F',
      'birth_year': 2000, 'body_weight_kg': 63.5, 'weight_class': '63', 'sessions': 4,
    });
    expect((d.usuario, d.nombre, d.sexo, d.pesoCorporalKg, d.sesiones), ('ana', 'Ana', 'F', 63.5, 4));
    final vacio = Deportista.desdeJson({'id': 'u2'});
    expect(vacio.sexo, isNull);
    expect(vacio.sesiones, 0);
  });

  test('sesión vencida solo con 401', () {
    expect(const ErrorCuenta(401, 'x').sesionVencida, isTrue);
    expect(const ErrorCuenta(0, 'x').sesionVencida, isFalse);
  });

  test('sin sesión iniciada mientras no hay token', () {
    final a = AjustesConexion();
    expect(a.sesionIniciada, isFalse);
    a.tokenDeportista = 't';
    expect(a.sesionIniciada, isTrue);
  });

  testWidgets('registro: valida contraseñas y consentimiento sin llamar al servidor', (t) async {
    // Pantalla alta: todo el formulario construido a la vez (ListView perezoso).
    t.view.physicalSize = const Size(1080, 5000);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(home: PantallaAcceso(ajustes: AjustesConexion(host: '127.0.0.1'))));
    await t.tap(find.text('Crear cuenta').first);
    await t.pumpAndSettle();
    final campos = find.byType(TextFormField);
    await t.enterText(campos.at(0), 'Ana Pérez');
    await t.enterText(campos.at(1), 'ana');
    await t.enterText(campos.at(2), 'secreta1');
    await t.enterText(campos.at(3), 'otra123');
    await t.tap(find.byWidgetPredicate((w) => w is FilledButton));
    await t.pump();
    expect(find.text('Las contraseñas no coinciden'), findsOneWidget);
    await t.enterText(campos.at(3), 'secreta1');
    await t.tap(find.byWidgetPredicate((w) => w is FilledButton));
    await t.pump();
    expect(find.text('Para crear la cuenta debes aceptar el uso de tus datos.'), findsOneWidget);
  });
}
