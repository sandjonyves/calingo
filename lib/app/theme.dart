import 'package:flutter/material.dart';

/// Thème de l'application, clair et sombre.
///
/// Les maquettes définitives sont reportées à une phase ultérieure (§8.4) :
/// ce thème reste volontairement sobre et centralisé pour être facile à
/// remplacer.
abstract final class AppTheme {
  static const Color seed = Color(0xFF0B7A75);

  /// Couleur associée à chaque langue, utilisée dans les bulles et badges.
  static const Color bamounColor = Color(0xFFB5541C);
  static const Color ewondoColor = Color(0xFF1F5FA8);

  static ThemeData light() => _build(Brightness.light);
  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final scheme = ColorScheme.fromSeed(
      seedColor: seed,
      brightness: brightness,
    );
    return ThemeData(
      colorScheme: scheme,
      useMaterial3: true,
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        centerTitle: false,
      ),
      inputDecorationTheme: const InputDecorationTheme(
        border: OutlineInputBorder(),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
      ),
    );
  }
}
