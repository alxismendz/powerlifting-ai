/// Paleta de colores azul/turquesa compartida por el tema de la app
/// (`main.dart`), la pantalla principal y el dibujo del esqueleto sobre la
/// cámara (`procesamiento/keypoints.dart`), para que toda la interfaz se
/// vea consistente.
library;

import 'package:flutter/material.dart';

/// Azul vívido: color principal de la app (botones, esqueleto, acentos).
const Color azulPrincipal = Color(0xFF2979FF);

/// Azul profundo: usado en degradados de fondo (barra superior, tarjetas).
const Color azulProfundo = Color(0xFF0D47A1);

/// Turquesa: color de acento (puntos del esqueleto, elementos destacados).
const Color turquesa = Color(0xFF1DE9B6);

/// Turquesa oscuro: usado en degradados y estados presionados/seleccionados.
const Color turquesaOscuro = Color(0xFF00BFA5);

/// Fondo general de la app: azul casi negro, para que los azules/turquesas
/// resalten más que sobre un negro puro.
const Color fondoOscuro = Color(0xFF0A0F1C);

/// Superficie de tarjetas y barras: un tono más claro que el fondo.
const Color superficieOscura = Color(0xFF121A2B);
