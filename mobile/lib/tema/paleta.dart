/// Paleta visual de Powerlifting AI.
/// Los colores legacy se conservan porque también se utilizan en el dibujo
/// del esqueleto y en componentes existentes del sistema.
library;

import 'package:flutter/material.dart';

// Identidad visual de la interfaz.
const Color fondoOscuro = Color(0xFF101827);
const Color superficieOscura = Color(0xFF1D2A3C);
const Color superficieElevada = Color(0xFF263449);
const Color textoSecundario = Color(0xFFAAB8C8);
const Color textoPrincipal = Color(0xFFF8FAFC);
const Color acentoInterfaz = Color(0xFF13B8A6);
const Color colorAdvertencia = Color(0xFFE9B949);
const Color colorError = Color(0xFFEF6461);

/// Fuente del texto dibujado en lienzos (CustomPainter), que no hereda el tema.
/// Es la tipografía del sistema en Android.
const String fuenteGraficos = 'Roboto';

// Compatibilidad con componentes existentes y dibujo de landmarks.
const Color azulPrincipal = Color(0xFF2979FF);
const Color azulProfundo = Color(0xFF0D47A1);
const Color turquesa = Color(0xFF1DE9B6);
const Color turquesaOscuro = Color(0xFF00BFA5);
