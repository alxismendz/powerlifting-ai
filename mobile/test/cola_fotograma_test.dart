import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:powerlifting_ai_movil/red/cola_fotograma.dart';

FotogramaListo _f(int ts) =>
    FotogramaListo(jpeg: Uint8List.fromList([0xFF, 0xD8]), rotacion: 90, tsMs: ts, conversionMs: 50);

void main() {
  test('convierte el siguiente fotograma mientras otro está en vuelo y lo entrega al liberarse', () {
    final c = ColaFotograma(fpsMaximo: 15);
    expect(c.empezarCaptura(0), isTrue);
    c.terminarCaptura(_f(0), generacion: c.generacion);
    expect(c.tomar(60)!.tsMs, 0); // se envía (queda en vuelo en el cliente)
    // Mientras el fotograma 0 está en vuelo, ya se puede convertir el siguiente.
    expect(c.empezarCaptura(70), isTrue);
    c.terminarCaptura(_f(70), generacion: c.generacion);
    expect(c.hayEnEspera, isTrue);
    expect(c.tomar(100)!.tsMs, 70); // llega la respuesta: sale de inmediato
  });

  test('respeta el límite de FPS, una sola conversión y un solo fotograma en espera', () {
    final c = ColaFotograma(fpsMaximo: 10); // 100 ms
    expect(c.empezarCaptura(0), isTrue);
    expect(c.empezarCaptura(150), isFalse); // ya está convirtiendo
    c.terminarCaptura(_f(0), generacion: c.generacion);
    expect(c.empezarCaptura(150), isFalse); // ya hay uno en espera
    c.tomar(160);
    expect(c.empezarCaptura(50), isFalse); // menos de 100 ms desde la última captura
    expect(c.empezarCaptura(100), isTrue);
  });

  test('descarta un fotograma en espera demasiado antiguo', () {
    final c = ColaFotograma(fpsMaximo: 15, edadMaximaMs: 250);
    c.empezarCaptura(0);
    c.terminarCaptura(_f(0), generacion: c.generacion);
    expect(c.tomar(400), isNull);
    expect(c.descartados, 1);
    expect(c.hayEnEspera, isFalse);
  });

  test('una conversión fallida no deja nada en espera ni bloquea la siguiente', () {
    final c = ColaFotograma(fpsMaximo: 15);
    c.empezarCaptura(0);
    c.terminarCaptura(null, generacion: c.generacion);
    expect(c.hayEnEspera, isFalse);
    expect(c.empezarCaptura(100), isTrue);
  });

  test('una conversión iniciada antes de cambiar de cámara no se envía', () {
    final c = ColaFotograma(fpsMaximo: 15);
    expect(c.empezarCaptura(0), isTrue);
    final gen = c.generacion;
    c.vaciar(); // cambio de cámara mientras convertía
    c.terminarCaptura(_f(0), generacion: gen);
    expect(c.hayEnEspera, isFalse);
    expect(c.descartados, 1);
    expect(c.empezarCaptura(100), isTrue);
  });
}
