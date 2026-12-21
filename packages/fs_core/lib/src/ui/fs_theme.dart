import 'package:material_ui/material_ui.dart';

/// Family Safety design tokens: blue header, white rounded cards on a light grey background.
abstract final class FsColors {
  static const blue = Color(0xFF1565C0); // 5.7:1 contrast with white text
  static const blueDark = Color(0xFF0D47A1);
  static const background = Color(0xFFF2F5FA);
  static const card = Colors.white;
  static const success = Color(0xFF1B7F3B);
  static const warning = Color(0xFF9A5B00);
  static const danger = Color(0xFFB3261E);
  static const muted = Color(0xFF5F6B7A);
}

abstract final class FsTheme {
  static const double radius = 16;

  static ThemeData light() {
    final scheme = ColorScheme.fromSeed(
      seedColor: FsColors.blue,
      primary: FsColors.blue,
      surface: FsColors.card,
      error: FsColors.danger,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: FsColors.background,
      appBarTheme: const AppBarTheme(backgroundColor: FsColors.blue, foregroundColor: Colors.white, elevation: 0),
      cardTheme: CardThemeData(
        color: FsColors.card,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(48),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(48),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      ),
      navigationBarTheme: const NavigationBarThemeData(
        backgroundColor: Colors.white,
        indicatorColor: Color(0xFFD6E4FA),
      ),
    );
  }
}
