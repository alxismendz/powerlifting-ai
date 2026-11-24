/// Punto de entrada de Powerlifting AI.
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
    const esquema = ColorScheme.dark(
      primary: acentoInterfaz,
      onPrimary: Color(0xFF07131D),
      secondary: acentoInterfaz,
      onSecondary: Color(0xFF07131D),
      tertiary: superficieElevada,
      surface: superficieOscura,
      onSurface: textoPrincipal,
      error: colorError,
    );

    return MaterialApp(
      title: 'Powerlifting AI',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorScheme: esquema,
        scaffoldBackgroundColor: fondoOscuro,
        appBarTheme: const AppBarTheme(
          backgroundColor: fondoOscuro,
          foregroundColor: textoPrincipal,
          elevation: 0,
          scrolledUnderElevation: 0,
          centerTitle: false,
          titleTextStyle: TextStyle(
            color: textoPrincipal,
            fontSize: 20,
            fontWeight: FontWeight.w700,
          ),
        ),
        cardTheme: CardThemeData(
          color: superficieOscura,
          elevation: 0,
          margin: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: Color(0xFF2B3A4F)),
          ),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: fondoOscuro,
          labelStyle: const TextStyle(color: textoSecundario),
          hintStyle: const TextStyle(color: textoSecundario),
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: Color(0xFF34445A)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: Color(0xFF34445A)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: acentoInterfaz, width: 1.5),
          ),
        ),
        chipTheme: ChipThemeData(
          backgroundColor: superficieOscura,
          selectedColor: acentoInterfaz,
          labelStyle: const TextStyle(color: textoPrincipal),
          secondaryLabelStyle: const TextStyle(color: Color(0xFF07131D)),
          side: const BorderSide(color: Color(0xFF34445A)),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: acentoInterfaz,
            foregroundColor: const Color(0xFF07131D),
            disabledBackgroundColor: superficieElevada,
            disabledForegroundColor: textoSecundario,
            minimumSize: const Size(48, 50),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            textStyle: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            foregroundColor: textoPrincipal,
            side: const BorderSide(color: Color(0xFF45566D)),
            minimumSize: const Size(48, 46),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
        floatingActionButtonTheme: const FloatingActionButtonThemeData(
          backgroundColor: acentoInterfaz,
          foregroundColor: Color(0xFF07131D),
        ),
        sliderTheme: const SliderThemeData(
          activeTrackColor: acentoInterfaz,
          thumbColor: acentoInterfaz,
        ),
      ),
      home: const PantallaConexion(),
    );
  }
}
