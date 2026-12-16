import 'package:flutter_test/flutter_test.dart';
import 'package:powerlifting_ai_movil/actualizacion/buscador_actualizacion.dart';
import 'package:powerlifting_ai_movil/actualizacion/version_app.dart';

Map<String, Object?> _release(String etiqueta,
        {bool apk = true, bool borrador = false, bool previa = false, String? digest}) =>
    {
      'tag_name': etiqueta,
      'draft': borrador,
      'prerelease': previa,
      'body': 'Notas de $etiqueta',
      'assets': [
        if (apk)
          {
            'name': 'powerlifting-ai-$etiqueta.apk',
            'size': 62224609,
            'browser_download_url': 'https://github.com/x/y/releases/download/$etiqueta/app.apk',
            if (digest != null) 'digest': digest,
          },
      ],
    };

void main() {
  group('VersionApp', () {
    test('lee etiquetas y versiones', () {
      expect(VersionApp.leer('android-v0.3.0')!.partes, [0, 3, 0]);
      expect(VersionApp.leer('0.3.0+4')!.compilacion, 4);
      expect(VersionApp.leer('v1.2')!.nombre, '1.2.0');
      expect(VersionApp.leer('escritorio-v1'), isNull);
      expect(VersionApp.leer('hola'), isNull);
    });

    test('compara por versión y, si es igual, por compilación', () {
      final instalada = VersionApp.leer('0.2.0+2')!;
      expect(VersionApp.leer('android-v0.3.0')!.esMasNuevaQue(instalada), isTrue);
      expect(VersionApp.leer('android-v0.2.0')!.esMasNuevaQue(instalada), isFalse);
      expect(VersionApp.leer('android-v0.2.0+3')!.esMasNuevaQue(instalada), isTrue);
      expect(VersionApp.leer('android-v0.1.9')!.esMasNuevaQue(instalada), isFalse);
      expect(VersionApp.leer('android-v0.10.0')!.esMasNuevaQue(VersionApp.leer('0.9.0')!), isTrue);
    });
  });

  group('BuscadorActualizacion', () {
    test('elige la versión Android más nueva con APK', () {
      final r = BuscadorActualizacion.elegirMasNueva([
        _release('android-v0.2.0'),
        _release('android-v0.4.0', apk: false),
        _release('android-v0.5.0', borrador: true),
        _release('android-v0.6.0', previa: true),
        _release('escritorio-v9.0.0'),
        _release('android-v0.3.0', digest: 'sha256:ABC123'),
      ]);
      expect(r!.etiqueta, 'android-v0.3.0');
      expect(r.sha256, 'abc123');
      expect(r.megas, '59');
      expect(r.notas, 'Notas de android-v0.3.0');
    });

    test('no avisa si la app ya está al día', () async {
      final b = BuscadorActualizacion(obtener: (_) async => [_release('android-v0.3.0')]);
      expect(await b.buscar(VersionApp.leer('0.3.0+3')!), isNull);
      expect((await b.buscar(VersionApp.leer('0.2.0+2')!))!.version.nombre, '0.3.0');
    });

    test('consulta las publicaciones del repositorio público', () async {
      Uri? pedida;
      final b = BuscadorActualizacion(obtener: (u) async {
        pedida = u;
        return <Object?>[];
      });
      expect(await b.buscar(VersionApp.leer('0.2.0')!), isNull);
      expect(pedida.toString(), 'https://api.github.com/repos/alxismendz/powerlifting-ai/releases?per_page=20');
    });

    test('ignora respuestas que no son una lista', () {
      expect(BuscadorActualizacion.elegirMasNueva({'message': 'API rate limit exceeded'}), isNull);
    });
  });
}
