/// Punto de entrada de Powerlifting AI (móvil).
library;

import 'package:flutter/material.dart';

import 'pantallas/pantalla_conexion.dart';
import 'tema/paleta.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const PowerliftingAiApp());
}

class PowerliftingAiApp extends StatelessWidget {
  const PowerliftingAiApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Powerlifting AI',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: fondoOscuro,
        colorScheme: const ColorScheme.dark(
          primary: azulPrincipal,
          onPrimary: Colors.white,
          secondary: turquesa,
          onSecondary: Colors.black,
          tertiary: turquesaOscuro,
          surface: superficieOscura,
          onSurface: Colors.white,
          error: Color(0xFFFF5252),
        ),
        cardTheme: CardThemeData(
          color: superficieOscura,
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
        chipTheme: ChipThemeData(
          backgroundColor: superficieOscura,
          selectedColor: turquesaOscuro,
          labelStyle: const TextStyle(color: Colors.white),
          secondaryLabelStyle: const TextStyle(color: Colors.black),
          side: BorderSide.none,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        ),
        floatingActionButtonTheme: const FloatingActionButtonThemeData(
          backgroundColor: azulPrincipal,
          foregroundColor: Colors.white,
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.transparent,
          elevation: 0,
          centerTitle: false,
        ),
      ),
      home: const PantallaConexion(),
    );
  }
}
